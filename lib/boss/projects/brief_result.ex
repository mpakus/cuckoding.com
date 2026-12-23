defmodule Boss.Projects.BriefResult do
  @moduledoc "Progress and published evidence for one committed documentation plan."
  import Ecto.Query
  alias Boss.Deliveries.{AutopilotBatch, Delivery, Step}
  alias Boss.Repo
  alias Boss.Tasks.Task

  def read(%{batch_id: nil}), do: nil

  def read(request) do
    # A repair pass may contain only the remaining tasks. Count current states
    # against the original batch, including plans with only a verification task.
    result =
      Repo.one(
        from a in "project_brief_tasks",
          join: gate in Task,
          on: gate.id == a.task_id,
          join: batch in AutopilotBatch,
          on: batch.id == ^request.batch_id and batch.project_id == ^request.project_id,
          left_join: t in Task,
          on: t.id in batch.task_ids and t.id != gate.id,
          where: a.intake_id == ^request.id,
          group_by: [gate.id, gate.state, a.source_revision_id],
          select: %{
            id: gate.id,
            state: gate.state,
            source_revision_id: a.source_revision_id,
            implementation_total: count(t.id),
            implementation_done: filter(count(t.id), t.state == "done")
          }
      )

    if result, do: Map.put(result, :publication, publication(request, result))
  end

  # Done already enforces complete coverage and verified integration. Follow
  # the final postcheck's own publication, including merge and repair reviews.
  defp publication(request, %{state: "done"} = gate) do
    Repo.one(
      from d in Delivery,
        join: post in Step,
        on: post.delivery_id == d.id and post.kind == "post_check" and post.status == "finished",
        join: publish in Step,
        on: publish.delivery_id == d.id and publish.id == post.input["publish_step_id"],
        join: review in Step,
        on: review.delivery_id == d.id and review.id == publish.input["review_step_id"],
        join: check in Step,
        on:
          check.delivery_id == d.id and
            check.id ==
              coalesce(review.input["check_step_id"], review.input["merge_check_step_id"]),
        left_join: author in Step,
        on:
          author.delivery_id == d.id and author.kind == "implement" and
            author.cycle == review.cycle and author.status == "finished",
        where:
          d.project_id == ^request.project_id and d.task_id == ^gate.id and
            d.spec_revision_id == ^gate.source_revision_id and d.status == "done" and
            d.cleanup == "group_empty" and d.config_hash == ^request.config_hash and
            d.reviewer == ^request.reviewer,
        where:
          publish.status == "finished" and review.status == "finished" and
            review.receipt["report"]["verdict"] == "approved" and
            check.status == "finished" and check.receipt["exit_code"] == 0 and
            check.receipt["output_hash"] == review.input["output_hash"] and
            post.receipt["exit_code"] == 0,
        where:
          d.integration_intent["candidate_commit"] == post.receipt["candidate_commit"] and
            publish.receipt["candidate_commit"] == post.receipt["candidate_commit"] and
            review.receipt["candidate_commit"] == post.receipt["candidate_commit"] and
            check.receipt["candidate_commit"] == post.receipt["candidate_commit"],
        select: %{
          commit: post.receipt["candidate_commit"],
          coverage: fragment("json_array_length(?, '$.report.acceptance')", review.receipt),
          implementer_model: author.input["model_profile"]["model"],
          reviewer_model: review.input["model_profile"]["model"]
        }
    )
  end

  defp publication(_, _), do: nil
end
