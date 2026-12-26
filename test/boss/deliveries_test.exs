defmodule Boss.DeliveriesTest do
  use Boss.DataCase
  alias Boss.{Deliveries, Projects, Runs, Tasks}
  @base String.duplicate("a", 40)
  @candidate String.duplicate("b", 40)
  @hash String.duplicate("c", 64)
  @catalog %{
    "version" => 2,
    "primary" => %{"model" => "gpt-5.6-sol", "reasoning_effort" => "high"},
    "resolver" => %{"model" => "gpt-5.6-terra", "reasoning_effort" => "xhigh"},
    "small" => nil,
    "fallbacks" => [
      %{"model" => "gpt-5.6-sol", "reasoning_effort" => "xhigh"},
      %{"model" => "gpt-5.6-terra", "reasoning_effort" => "xhigh"}
    ]
  }

  for {verdict, status} <- [{"changes_requested", "failed"}, {"needs_spec_revision", "unclear"}] do
    @tag intake_mode: "documentation"
    test "spec rework carries every issue and the #{status} criterion's evidence to Backlog", c do
      {d, plan, check} = checked(c)
      messages = Enum.map(1..10, &"Repair item #{&1}.")

      report = %{
        "verdict" => unquote(verdict),
        "summary" => "Revise this behavior",
        "acceptance" => [
          %{
            "criterion" => "Saved criterion",
            "status" => unquote(status),
            "evidence" => "Observed the wrong result."
          }
        ],
        "issues" => Enum.map(messages, &%{"criterion" => "Saved criterion", "message" => &1})
      }

      assert {:ok, ^report} =
               Deliveries.Protocol.review(JSON.encode!(report), plan.receipt["report"])

      stage(d, "review", 1, review_input(d, plan, check), %{
        "candidate_commit" => @candidate,
        "report" => report
      })

      {:ok, blocked} = Deliveries.complete(d.id, "blocked", "Review repair budget exhausted")

      assert [task_id] =
               Deliveries.SpecRework.refine_settled_deliveries(
                 c.project.id,
                 [{nil, nil, blocked, nil}],
                 1
               )

      assert %{state: "new", spec_revision_id: revision_id} = Tasks.get_task!(task_id)
      assert [original, refined] = Projects.list_spec_revisions(c.task.spec_id)
      assert original.id == d.spec_revision_id and refined.id == revision_id
      assert String.starts_with?(refined.original_text, original.original_text)
      assert refined.original_text =~ "#{unquote(status)}: Saved criterion"
      assert refined.original_text =~ "Observed the wrong result."
      for message <- messages, do: assert(refined.original_text =~ message)
    end
  end

  @tag intake_mode: "documentation"
  test "oversized review feedback stays intact on the blocked delivery", c do
    messages = Enum.map(1..14, &("#{&1}. " <> String.duplicate("項", 600)))
    {d, _plan, _check, review} = rejected(Map.put(c, :review_messages, messages))

    assert byte_size(JSON.encode!(review.receipt["report"])) > 24_000

    assert [] =
             Deliveries.SpecRework.refine_settled_deliveries(
               c.project.id,
               [{nil, nil, d, nil}],
               1
             )

    assert %{state: "blocked", spec_revision_id: pin} = Tasks.get_task!(c.task.id)
    assert pin == d.spec_revision_id
    assert [_] = Projects.list_spec_revisions(c.task.spec_id)
    [latest] = Enum.filter(Deliveries.steps(d.id), &(&1.id == review.id))
    assert Enum.map(latest.receipt["report"]["issues"], & &1["message"]) == messages
  end

  @tag intake_mode: "documentation"
  test "a later owner-only resolver decision keeps a rejected task in Needs input", c do
    {d, plan, check, rejected} = rejected(c, false)
    action = "Owner must choose which account to use."

    report = %{
      "summary" => "Needs an owner decision",
      "assumptions" => [],
      "steps" => ["Wait for the account choice."],
      "external_action" => action
    }

    input = %{
      "plan_step_id" => plan.id,
      "candidate_commit" => @candidate,
      "source_step_id" => rejected.id,
      "workspace" => check.input["workspace"],
      "input_hash" => @hash,
      "feedback_hash" => @hash
    }

    Enum.reduce(1..2, rejected, fn attempt, previous ->
      stage(
        d,
        "resolve",
        1,
        Map.merge(input, %{"resolution_attempt" => attempt, "parent_step_id" => previous.id}),
        %{"candidate_commit" => @candidate, "report" => report}
      )
    end)

    {:ok, blocked} = Deliveries.complete(d.id, "needs_input", action)

    assert [] =
             Deliveries.SpecRework.refine_settled_deliveries(
               c.project.id,
               [{nil, nil, blocked, nil}],
               1
             )

    assert %{state: "needs_input", spec_revision_id: pin} = Tasks.get_task!(c.task.id)
    assert pin == d.spec_revision_id
    assert [_] = Projects.list_spec_revisions(c.task.spec_id)
  end

  test "the author cannot review its own implementation or merge candidate", c do
    {delivery, plan, check} = checked(c)

    author =
      Enum.find(Deliveries.steps(delivery.id), &(&1.kind == "implement")).input["model_profile"]

    assert author == @catalog["primary"]

    input = review_input(delivery, plan, check)

    forged =
      Map.merge(input, %{
        "model_profile" => author,
        "spec_revision_id" => delivery.spec_revision_id
      })

    assert {:error, :invalid_step} = Deliveries.begin_step(delivery.id, "review", 1, forged)
    assert {:error, error} = raw_stage(delivery, "review", forged, 1)
    assert Exception.message(error) =~ "pinned catalog"
    other_model = Map.put(forged, "model_profile", @catalog["resolver"])
    assert {:error, error} = raw_stage(delivery, "review", other_model, 2)
    assert Exception.message(error) =~ "pinned catalog"

    assert {:error, error} =
             raw_stage(delivery, "review", Map.put(other_model, "check_step_id", plan.id), 1)

    assert Exception.message(error) =~ "pinned catalog"

    assert {:error, error} =
             raw_stage(delivery, "review", Map.put(other_model, "candidate_commit", @base), 1)

    assert Exception.message(error) =~ "pinned catalog"

    review = review(delivery, plan, check)
    assert review.input["model_profile"] == @catalog["resolver"]

    {:ok, _} = Deliveries.complete(delivery.id, "ready_to_merge")

    {:ok, {:new, delivery}} =
      Deliveries.admit_integration(c.project.id, delivery.id, Ecto.UUID.generate())

    {merge, merge_check} = merge_checked(delivery, plan, check, review)
    input = merge_review_input(delivery, plan, merge, merge_check, review)

    assert {:error, error} =
             raw_stage(delivery, "merge_review", Map.put(input, "model_profile", author), 1)

    assert Exception.message(error) =~ "pinned catalog"
    assert {:ok, peer} = Deliveries.begin_step(delivery.id, "merge_review", 1, input)
    assert peer.input["model_profile"] == @catalog["resolver"]
  end

  test "claiming an earlier queued request and explicitly retrying it retain its original model policies",
       c do
    {:ok, config, hash} = Boss.Checks.Command.parse_workflow("true")

    request =
      Repo.insert!(%Boss.Deliveries.Request{
        id: Ecto.UUID.generate(),
        command_id: Ecto.UUID.generate(),
        project_id: c.project.id,
        task_id: c.task.id,
        spec_revision_id: c.task.spec_revision_id,
        admitted_version: c.task.state_version,
        reviewer: "codex",
        autonomy_version: 1,
        routing_version: 2,
        check_config: config,
        config_hash: hash
      })

    # A pre-policy request may have a pool assignment without using it for Codex routing.
    {:ok, _} =
      Boss.Projects.RoleBindings.select(c.project.id, "implementer", "saved:codex:gpt-5.6-terra")

    {:ok, {:started, _, original}} = Boss.Deliveries.Queue.claim(request.id)
    assert %{model_id: "gpt-5.6-terra"} = Boss.Projects.RoleBindings.pinned_implementer(original)
    assert Deliveries.codex_selection(original) == nil
    {parent, _, _, review} = rejected(Map.put(c, :claimed_delivery, original))
    assert review.input["model_profile"] == @catalog["primary"]
    {:ok, {:new, child}} = Deliveries.admit_retry(c.project.id, parent.id, Ecto.UUID.generate())
    assert Deliveries.codex_selection(child) == nil
    assert child.model_catalog == @catalog

    assert Repo.query!(
             "SELECT peer_review_version, implementer_policy_version FROM deliveries WHERE id=?",
             [child.id]
           ).rows ==
             [[0, 0]]

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET implementer_policy_version=1 WHERE id=?", [
               child.id
             ])

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET peer_review_version=1 WHERE id=?", [child.id])
  end

  test "new Autopilot items inherit peer review and cannot link to a historical loop", c do
    alias Boss.Deliveries.{Autopilot, AutopilotBatch, Queue}
    {:ok, config, hash} = Boss.Checks.Command.parse_workflow("true")

    old =
      Repo.insert!(%AutopilotBatch{
        id: Ecto.UUID.generate(),
        command_id: Ecto.UUID.generate(),
        project_id: c.project.id,
        task_ids: [c.task.id],
        reviewer: "codex",
        autonomy_version: 1,
        routing_version: 2,
        check_config: config,
        config_hash: hash
      })

    assert {:ok, _} = Autopilot.cancel(c.project.id, old.id, old.version)

    {:ok, batch} =
      Autopilot.admit(
        c.project.id,
        Ecto.UUID.generate(),
        [c.task.id],
        "true",
        "codex",
        false,
        nil,
        spec_loop: true
      )

    assert Repo.query!(
             "SELECT peer_review_version, implementer_policy_version FROM autopilots WHERE id=?",
             [batch.id]
           ).rows ==
             [[1, 1]]

    assert Repo.query!(
             "SELECT r.peer_review_version, r.implementer_policy_version FROM delivery_requests r JOIN autopilot_items i ON i.request_id=r.id WHERE i.autopilot_id=?",
             [batch.id]
           ).rows == [[1, 1]]

    for field <- ~w(parent_autopilot_id next_autopilot_id) do
      assert {:error, e} =
               Repo.query("UPDATE autopilot_loop_configs SET #{field}=? WHERE autopilot_id=?", [
                 old.id,
                 batch.id
               ])

      assert Exception.message(e) =~ "inherit peer review policy"
    end

    [request] = Queue.list(c.project.id, c.task.id)
    assert {:ok, {:started, _, delivery}} = Queue.claim(request.id)

    assert Repo.query!(
             "SELECT peer_review_version, implementer_policy_version FROM deliveries WHERE id=?",
             [delivery.id]
           ).rows ==
             [[1, 1]]
  end

  test "explicit review retry pins source and replays before changed readiness", c do
    {parent, plan, check, rejected} = rejected(c)
    # A pool added after the parent completed cannot supply historical model evidence.
    Repo.insert!(%Boss.Projects.ImplementerPoolItem{
      project_id: c.project.id,
      agent_id: "cursor",
      model_id: "later",
      binding_tag: "later"
    })

    command = Ecto.UUID.generate()
    assert {:ok, {:new, child}} = Deliveries.admit_retry(c.project.id, parent.id, command)
    assert Repo.get(Boss.Deliveries.ImplementerBinding, child.id) == nil
    assert child.retry_review_id == rejected.id
    assert child.spec_revision_id == parent.spec_revision_id
    assert child.check_config == parent.check_config
    assert child.reviewer == parent.reviewer
    assert child.routing_version == parent.routing_version
    assert child.model_catalog == parent.model_catalog
    assert Deliveries.steps(child.id) == []
    assert {:ok, source} = Boss.Deliveries.Retry.source(child)
    assert source.parent == parent
    assert source.plan == %{plan | project_id: nil}
    assert source.check == %{check | project_id: nil}
    assert source.review == %{rejected | project_id: nil}

    assert {:ok, {:existing, ^child}} =
             Deliveries.admit_retry(c.project.id, parent.id, command, true)

    assert {:error, :idempotency_conflict} =
             Deliveries.admit(c.project.id, c.task.id, command, "true")

    assert {:error, :retry_unavailable} =
             Deliveries.admit_retry(c.project.id, parent.id, Ecto.UUID.generate())

    assert {:error, :not_found} =
             Deliveries.admit_retry(c.project.id + 1, parent.id, Ecto.UUID.generate())

    assert Deliveries.get(c.project.id, parent.id) == parent

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET retry_review_id=NULL WHERE id=?", [child.id])

    assert {:ok, cancelled} = Deliveries.complete(child.id, "cancelled")

    assert {:ok, {:existing, ^cancelled}} =
             Deliveries.admit_retry(c.project.id, parent.id, command)
  end

  test "explicit retry uses the original implementer binding after a pool change", c do
    alias Boss.Deliveries.ImplementerBinding
    alias Boss.Projects.{ImplementerPoolItem, RoleBindings}

    pool =
      Repo.insert!(%ImplementerPoolItem{
        project_id: c.project.id,
        agent_id: "cursor",
        model_id: "initial",
        binding_tag: "original",
        position: 0
      })

    {parent, _, _, _} = rejected(c)
    Repo.update!(Ecto.Changeset.change(pool, model_id: "replacement", binding_tag: "replacement"))
    {:ok, {:new, retry}} = Deliveries.admit_retry(c.project.id, parent.id, Ecto.UUID.generate())

    assert %{model_id: "initial", binding_tag: "original"} =
             Repo.get(ImplementerBinding, retry.id)

    assert %{model_id: "initial"} =
             RoleBindings.with_delivery_scope(c.project.id, retry.id, fn ->
               RoleBindings.selection_for(c.project.id, "implementer", "cursor")
             end)
  end

  test "a failed implementer binding insert rolls back admission and its task event", c do
    Repo.insert!(%Boss.Projects.ImplementerPoolItem{
      project_id: c.project.id,
      agent_id: "cursor",
      model_id: "initial",
      binding_tag: "original",
      position: 0
    })

    Repo.query!(
      "CREATE TRIGGER fail_binding BEFORE INSERT ON delivery_implementer_bindings BEGIN SELECT RAISE(ABORT, 'fixture'); END"
    )

    command = Ecto.UUID.generate()
    assert {:error, :storage_error} = Deliveries.admit(c.project.id, c.task.id, command, "true")
    assert Repo.get_by(Deliveries.Delivery, command_id: command) == nil
    assert Tasks.get_task!(c.task.id).state_version == c.task.state_version
  end

  test "failed workflow retry pins an explicit seed and replays only the same commit", c do
    # This retained parent used the historical direct-repair policy.
    {parent, plan, _, review} = rejected(Map.put(c, :autonomy_version, 0), false)
    seed = String.duplicate("e", 40)
    command = Ecto.UUID.generate()

    assert {:error, :retry_unavailable} =
             Deliveries.admit_retry(c.project.id, parent.id, command, false, seed)

    implementation =
      stage(
        parent,
        "implement",
        2,
        %{"plan_step_id" => plan.id, "parent_step_id" => review.id},
        %{
          "workspace" => parent.intent,
          "head_commit" => @base
        }
      )

    workspace = candidate_workspace(parent.intent)

    snapshot =
      stage(parent, "snapshot", 2, %{"implementation_step_id" => implementation.id}, %{
        "workspace" => workspace,
        "candidate_commit" => @candidate
      })

    stage(
      parent,
      "check",
      2,
      %{
        "snapshot_step_id" => snapshot.id,
        "plan_step_id" => plan.id,
        "workspace" => workspace,
        "candidate_commit" => @candidate
      },
      %{"output_complete" => true, "output_hash" => @hash, "candidate_commit" => @candidate}
    )

    {:ok, parent} = Deliveries.complete(parent.id, "failed", "Review input exceeds bounds")
    assert {:error, :retry_unavailable} = Deliveries.admit_retry(c.project.id, parent.id, command)

    assert {:error, :invalid_command} =
             Deliveries.admit_retry(c.project.id, parent.id, command, false, "deadbeef")

    assert {:ok, {:new, child}} =
             Deliveries.admit_retry(c.project.id, parent.id, command, false, seed)

    assert child.retry_review_id == review.id
    assert child.retry_candidate_commit == seed
    assert {:ok, %{candidate_commit: ^seed}} = Boss.Deliveries.Retry.source(child)

    assert {:ok, {:existing, ^child}} =
             Deliveries.admit_retry(c.project.id, parent.id, command, true, seed)

    assert {:error, :idempotency_conflict} =
             Deliveries.admit_retry(c.project.id, parent.id, command, true, @candidate)

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET retry_candidate_commit=NULL WHERE id=?", [child.id])
  end

  test "review retry cannot skip fresh snapshot and checks or change old criteria", c do
    {parent, _plan, _check, _review} = rejected(c)
    {:ok, {:new, child}} = Deliveries.admit_retry(c.project.id, parent.id, Ecto.UUID.generate())
    intent = Map.put(parent.intent, "run_id", child.id)
    changed_base = Map.put(intent, "base_commit", @candidate)
    assert {:error, :invalid_intent} = Deliveries.set_intent(child.id, changed_base)

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET intent=? WHERE id=?", [
               JSON.encode!(changed_base),
               child.id
             ])

    {:ok, child} = Deliveries.set_intent(child.id, intent)

    {:ok, plan} =
      Deliveries.begin_step(child.id, "plan", 0, %{
        "workspace" => intent,
        "source_review_id" => child.retry_review_id
      })

    weakened = %{
      "summary" => "New plan",
      "steps" => ["Implement"],
      "acceptance" => ["Weaker criterion"]
    }

    assert {:error, :invalid_receipt} =
             Deliveries.finish_step(plan.id, process_receipt(%{"report" => weakened}))

    assert {:error, _} =
             Repo.query(
               "UPDATE delivery_steps SET status='finished',receipt=? WHERE id=?",
               [JSON.encode!(process_receipt(%{"report" => weakened})), plan.id]
             )

    report = %{
      "summary" => "Fix retained findings",
      "steps" => ["Implement"],
      "acceptance" => ["Saved criterion"]
    }

    {:ok, plan} = Deliveries.finish_step(plan.id, process_receipt(%{"report" => report}))

    assert {:error, :invalid_step} =
             Deliveries.begin_step(child.id, "implement", 1, %{"plan_step_id" => plan.id})

    for cycle <- 0..3 do
      assert {:error, _} = raw_stage(child, "implement", %{"plan_step_id" => plan.id}, cycle)
    end

    assert {:error, :missing_evidence} = Deliveries.complete(child.id, "ready_to_merge")
  end

  test "ordinary start UUID cannot be reinterpreted as a review retry", c do
    {parent, _, _, _} = rejected(c)
    command = Ecto.UUID.generate()
    {:ok, {:new, ordinary}} = Deliveries.admit(c.project.id, c.task.id, command, "true")

    assert {:error, :idempotency_conflict} =
             Deliveries.admit_retry(c.project.id, parent.id, command)

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET retry_review_id=? WHERE id=?", [
               "invalid",
               ordinary.id
             ])
  end

  setup context do
    project =
      Repo.insert!(%Projects.Project{
        name: "Delivery",
        root_path: "/delivery",
        git_common_dir: "/delivery/.git",
        specs_path: "/delivery/specs",
        base_branch: "main",
        intake_mode: Map.get(context, :intake_mode, "specs")
      })

    {:ok, record} =
      Projects.record_spec(project.id, %{
        relative_path: "one.md",
        title: "One",
        original_text: "# One"
      })

    %{project: project, task: record.task}
  end

  test "admission pins revision and command, owns gaps and replays without advancing task", c do
    id = Ecto.UUID.generate()
    assert {:ok, {:new, d}} = Deliveries.admit(c.project.id, c.task.id, id, "mix test")
    assert d.spec_revision_id == c.task.spec_revision_id
    assert d.routing_version == 2 and d.model_catalog == %{}
    assert Tasks.get_task!(c.task.id).state == "planning"

    assert {:ok, {:existing, ^d}} =
             Deliveries.admit(c.project.id, c.task.id, id, "mix test", true)

    assert {:error, :idempotency_conflict} =
             Deliveries.admit(c.project.id, c.task.id, id, "mix test other")

    assert {:error, :task_unavailable} = Runs.admit(c.project.id, c.task.id, Ecto.UUID.generate())
    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "done")
    assert {:ok, cancelled} = Deliveries.complete(d.id, "cancelled", "Stopped")
    assert cancelled.status == "cancelled"
    assert Tasks.get_task!(c.task.id).state == "cancelled"

    assert {:ok, {:existing, ^cancelled}} =
             Deliveries.admit(c.project.id, c.task.id, id, "mix test")
  end

  test "manual runs block managed admission and foreign projects cannot borrow task", c do
    assert {:error, :not_found} =
             Deliveries.admit(c.project.id + 1, c.task.id, Ecto.UUID.generate(), "true")

    assert {:ok, {:new, _}} = Runs.admit(c.project.id, c.task.id, Ecto.UUID.generate())

    assert {:error, :busy} =
             Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    assert Tasks.get_task!(c.task.id).state == "new"
  end

  test "reviewer is pinned before effects and changed reviewer cannot replay a command", c do
    command = Ecto.UUID.generate()

    assert {:ok, {:new, d}} =
             Deliveries.admit(c.project.id, c.task.id, command, "true", "claude", false)

    assert d.reviewer == "claude"
    assert Deliveries.steps(d.id) == []

    assert {:ok, {:existing, ^d}} =
             Deliveries.admit(c.project.id, c.task.id, command, "true", "claude", true)

    assert {:error, :idempotency_conflict} =
             Deliveries.admit(c.project.id, c.task.id, command, "true")

    assert {:ok, cancelled} = Deliveries.complete(d.id, "cancelled")

    assert {:ok, {:new, next}} =
             Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    assert next.reviewer == "codex"

    assert {:ok, {:existing, ^cancelled}} =
             Deliveries.admit(c.project.id, c.task.id, command, "true", "claude", true)

    assert length(Tasks.list_events(c.task.id)) == 3
  end

  test "invalid reviewer has no effects and stored reviewer cannot be changed", c do
    for reviewer <- [nil, "", "Claude", "unknown", :claude] do
      assert {:error, :invalid_command} =
               Deliveries.admit(
                 c.project.id,
                 c.task.id,
                 Ecto.UUID.generate(),
                 "true",
                 reviewer,
                 false
               )
    end

    assert Tasks.get_task!(c.task.id).state == "new"
    assert Deliveries.list(c.project.id, c.task.id) == []
    assert Tasks.list_events(c.task.id) == []

    {:ok, {:new, d}} = Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    for reviewer <- ["claude", "unknown", nil] do
      assert {:error, %Exqlite.Error{}} =
               Repo.query("UPDATE deliveries SET reviewer=? WHERE id=?", [reviewer, d.id])
    end

    assert Deliveries.get(c.project.id, d.id).reviewer == "codex"
  end

  test "workflow transitions cannot take caller-selected states or evidence", c do
    {:ok, {:new, d}} = Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    assert {:error, :invalid_command} =
             Tasks.transition(c.task.id, %{
               command_id: "fake",
               expected_version: d.task_version,
               action: "delivery_progress",
               delivery_id: d.id
             })

    assert {:error, :invalid_command} =
             Tasks.transition(c.task.id, %{
               command_id: d.id <> ":fake",
               expected_version: d.task_version,
               action: "delivery_progress",
               delivery_id: d.id,
               state: "done"
             })

    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "ready_to_merge")

    assert {:error, :busy} =
             Deliveries.admit_integration(c.project.id, d.id, Ecto.UUID.generate())
  end

  test "only the complete checked plan and explicit publication can produce Done", c do
    {d, plan, check} = checked(c)
    reviewed = review(d, plan, check)
    assert {:ok, ready} = Deliveries.complete(d.id, "ready_to_merge")
    assert Tasks.get_task!(c.task.id).state == "ready_to_merge"
    assert {:error, :not_active} = Deliveries.complete(d.id, "done")
    command = Ecto.UUID.generate()
    assert {:ok, {:new, integrating}} = Deliveries.admit_integration(c.project.id, d.id, command)
    assert integrating.task_version > ready.task_version
    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "done")

    intent = %{
      "delivery_id" => d.id,
      "base_commit" => @base,
      "candidate_commit" => @candidate,
      "candidate" => check.input["workspace"],
      "repo_path" => c.project.root_path,
      "base_branch" => c.project.base_branch
    }

    assert {:error, :invalid_intent} =
             Deliveries.set_integration_intent(d.id, %{intent | "candidate_commit" => @base})

    assert {:ok, _} = Deliveries.set_integration_intent(d.id, intent)

    publish =
      stage(d, "publish", 1, %{"intent" => intent, "review_step_id" => reviewed.id}, %{
        "candidate_commit" => @candidate
      })

    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "done")

    input = %{
      "publish_step_id" => publish.id,
      "intent" => intent,
      "config_hash" => d.config_hash
    }

    assert {:error, :invalid_step} =
             Deliveries.begin_step(d.id, "post_check", 1, %{input | "config_hash" => @hash})

    stage(d, "post_check", 1, input, %{
      "candidate_commit" => @candidate,
      "output_complete" => true,
      "output_hash" => @hash
    })

    assert {:ok, done} = Deliveries.complete(d.id, "done")
    assert Tasks.get_task!(c.task.id).state == "done"
    assert {:ok, {:existing, ^done}} = Deliveries.admit_integration(c.project.id, d.id, command)

    assert {:ok, {:existing, ^done}} =
             Deliveries.admit(c.project.id, c.task.id, d.command_id, "true")

    assert {:error, :idempotency_conflict} =
             Deliveries.admit_integration(c.project.id, d.id, Ecto.UUID.generate())

    assert {:error, :not_active} = Deliveries.complete(d.id, "failed")
    events = Tasks.list_events(c.task.id)
    assert List.last(events).to_state == "done"
    assert Enum.count(events, &(&1.to_state == "ready_to_merge")) == 1
  end

  test "adoption retires a Ready approval atomically and it cannot integrate the new source", c do
    {delivery, plan, check} = checked(c)
    review(delivery, plan, check)
    {:ok, ready} = Deliveries.complete(delivery.id, "ready_to_merge")

    {:ok, next} =
      Projects.record_spec(c.project.id, %{
        relative_path: "one.md",
        original_text: "# Revised",
        title: "Revised"
      })

    command = %{
      command_id: Ecto.UUID.generate(),
      action: "adopt_revision",
      project_id: c.project.id,
      spec_revision_id: next.revision.id,
      expected_version: ready.task_version
    }

    before_steps = Deliveries.steps(delivery.id)

    Repo.query!(
      "CREATE TRIGGER reject_adoption BEFORE INSERT ON task_events WHEN NEW.action='adopt_revision' BEGIN SELECT RAISE(ABORT, 'fixture'); END"
    )

    assert {:error, :storage_error} = Tasks.transition(c.task.id, command)
    assert Deliveries.get(c.project.id, delivery.id) == ready
    Repo.query!("DROP TRIGGER reject_adoption")
    assert {:ok, _} = Tasks.transition(c.task.id, command)
    retired = Deliveries.get(c.project.id, delivery.id)
    assert retired.status == "cancelled"
    assert retired.reason =~ "newer task source"
    assert retired.spec_revision_id == c.task.spec_revision_id
    assert Deliveries.steps(delivery.id) == before_steps
    assert Tasks.get_task!(c.task.id).state == "new"

    assert {:error, :not_ready} =
             Deliveries.admit_integration(c.project.id, delivery.id, Ecto.UUID.generate())

    assert {:ok, {:new, fresh}} =
             Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    assert fresh.spec_revision_id == next.revision.id
  end

  test "an unresolved integration intent blocks source adoption after known cleanup", c do
    {delivery, plan, check} = checked(c)
    review(delivery, plan, check)
    {:ok, _} = Deliveries.complete(delivery.id, "ready_to_merge")

    {:ok, {:new, _}} =
      Deliveries.admit_integration(c.project.id, delivery.id, Ecto.UUID.generate())

    intent = %{
      "delivery_id" => delivery.id,
      "base_commit" => @base,
      "candidate_commit" => @candidate,
      "candidate" => check.input["workspace"],
      "repo_path" => c.project.root_path,
      "base_branch" => c.project.base_branch
    }

    {:ok, _} = Deliveries.set_integration_intent(delivery.id, intent)
    {:ok, _stopped} = Deliveries.complete(delivery.id, "cancelled", "Stopped during integration")

    {:ok, next} =
      Projects.record_spec(c.project.id, %{
        relative_path: "one.md",
        original_text: "# Revised",
        title: "Revised"
      })

    assert {:error, :integration_unresolved} =
             Tasks.transition(c.task.id, %{
               command_id: Ecto.UUID.generate(),
               action: "adopt_revision",
               project_id: c.project.id,
               spec_revision_id: next.revision.id,
               expected_version: Tasks.get_task!(c.task.id).state_version
             })

    assert Tasks.get_task!(c.task.id).spec_revision_id == c.task.spec_revision_id
  end

  test "different candidate, configuration or plan criteria cannot borrow a passing check", c do
    {d, plan, check} = checked(c)
    input = review_input(d, plan, check)

    for invalid <- [
          %{input | "candidate_commit" => @base},
          %{input | "config_hash" => @hash},
          %{input | "original_base" => @candidate},
          %{input | "check_step_id" => Ecto.UUID.generate()}
        ] do
      assert {:error, :invalid_step} = Deliveries.begin_step(d.id, "review", 1, invalid)
    end

    review(d, plan, check, "Unrelated criterion")
    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "ready_to_merge")
    refute Tasks.get_task!(c.task.id).state == "done"
  end

  test "task version drift blocks approval even with a matching review", c do
    {d, plan, check} = checked(c)
    review(d, plan, check)
    task = Tasks.get_task!(c.task.id)

    assert {:ok, _} =
             Tasks.transition(task.id, %{
               command_id: "external-cancel",
               expected_version: task.state_version,
               action: "cancel",
               reason: "User cancelled"
             })

    assert {:error, :stale_state} = Deliveries.complete(d.id, "ready_to_merge")
    assert {:ok, _} = Deliveries.complete(d.id, "cancelled")
    assert Tasks.get_task!(task.id).state == "cancelled"
  end

  test "fresh explicit start retires a stale approval without reusing its evidence", c do
    {d, plan, check} = checked(c)
    review(d, plan, check)
    {:ok, ready} = Deliveries.complete(d.id, "ready_to_merge")

    assert {:ok, _} =
             Tasks.transition(c.task.id, %{
               command_id: "cancel-approved",
               expected_version: ready.task_version,
               action: "cancel",
               reason: "Start again"
             })

    assert {:error, :stale_state} =
             Deliveries.admit_integration(c.project.id, d.id, Ecto.UUID.generate())

    assert {:ok, {:new, fresh}} =
             Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    refute fresh.id == d.id
    assert Deliveries.get(c.project.id, d.id).status == "cancelled"
    assert Deliveries.steps(fresh.id) == []
    assert Tasks.get_task!(c.task.id).state == "planning"
    assert {:error, :missing_evidence} = Deliveries.complete(fresh.id, "done")
  end

  test "database refuses forged terminal state and immutable history updates", c do
    {d, _plan, check} = checked(c)

    for status <- ["ready_to_merge", "done"] do
      assert {:error, %Exqlite.Error{}} =
               Ecto.Adapters.SQL.query(
                 Repo,
                 "UPDATE deliveries SET status=?, cleanup='group_empty' WHERE id=?",
                 [status, d.id]
               )
    end

    assert {:error, %Exqlite.Error{}} =
             Ecto.Adapters.SQL.query(Repo, "UPDATE delivery_steps SET receipt='{}' WHERE id=?", [
               check.id
             ])

    assert {:error, %Exqlite.Error{}} =
             Ecto.Adapters.SQL.query(Repo, "DELETE FROM delivery_steps WHERE id=?", [check.id])

    assert {:error, %Exqlite.Error{}} =
             Ecto.Adapters.SQL.query(Repo, "UPDATE deliveries SET config_hash=? WHERE id=?", [
               @hash,
               d.id
             ])

    assert {:ok, _} = Deliveries.complete(d.id, "cancelled")

    assert {:error, %Exqlite.Error{}} =
             Ecto.Adapters.SQL.query(
               Repo,
               "UPDATE deliveries SET reason='overwritten' WHERE id=?",
               [d.id]
             )
  end

  test "inserted terminal deliveries and completed steps cannot bypass evidence producers", c do
    assert {:error, %Exqlite.Error{}} =
             Ecto.Adapters.SQL.query(
               Repo,
               """
               INSERT INTO deliveries(id, project_id, task_id, spec_revision_id, command_id,
                 admitted_version, task_version, check_config, config_hash, status, cleanup, inserted_at, updated_at)
               VALUES(?,?,?,?,?,0,0,'{}',?,'done','group_empty',CURRENT_TIMESTAMP,CURRENT_TIMESTAMP)
               """,
               [
                 Ecto.UUID.generate(),
                 c.project.id,
                 c.task.id,
                 c.task.spec_revision_id,
                 Ecto.UUID.generate(),
                 @hash
               ]
             )

    {:ok, {:new, d}} = Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")

    assert {:error, %Exqlite.Error{}} =
             Ecto.Adapters.SQL.query(
               Repo,
               """
               INSERT INTO delivery_steps(id, delivery_id, number, kind, cycle, input, receipt, status, inserted_at, updated_at)
               VALUES(?,?,1,'plan',0,'{}','{"status":"finished","cleanup":"group_empty"}','finished',CURRENT_TIMESTAMP,CURRENT_TIMESTAMP)
               """,
               [Ecto.UUID.generate(), d.id]
             )

    assert Deliveries.steps(d.id) == []
    refute Tasks.get_task!(c.task.id).state == "done"
  end

  test "merge must preserve original lineage and cannot publish an unreviewed new target", c do
    {d, plan, check, original} = integrating(c)
    input = merge_input(d, plan, check, original)

    for changed <- [
          Map.put(input, "original_candidate", @base),
          Map.put(input, "target_commit", @base),
          Map.put(input, "original_review_step_id", Ecto.UUID.generate()),
          Map.put(input, "workspace", check.input["workspace"])
        ] do
      assert {:error, :invalid_step} = Deliveries.begin_step(d.id, "merge", 1, changed)
      assert {:error, _} = raw_stage(d, "merge", changed)
    end

    assert {:ok, merge} = Deliveries.begin_step(d.id, "merge", 1, input)

    assert {:error, :invalid_receipt} =
             Deliveries.finish_step(
               merge.id,
               process_receipt(%{
                 "candidate_commit" => input["target_commit"],
                 "workspace" => input["workspace"]
               })
             )

    assert {:ok, merge} =
             Deliveries.finish_step(
               merge.id,
               process_receipt(%{
                 "candidate_commit" => String.duplicate("e", 40),
                 "workspace" => input["workspace"]
               })
             )

    old_intent = integration_intent(d, check.input["workspace"], @base, @candidate)
    assert {:error, :missing_evidence} = Deliveries.set_integration_intent(d.id, old_intent)

    assert {:error, _} =
             Repo.query("UPDATE deliveries SET integration_intent=? WHERE id=?", [
               JSON.encode!(old_intent),
               d.id
             ])

    assert {:error, :invalid_step} =
             Deliveries.begin_step(d.id, "publish", 1, %{
               "intent" => old_intent,
               "review_step_id" => original.id
             })

    assert {:error, _} = raw_stage(d, "merge_review", %{"merge_step_id" => merge.id})
    assert Tasks.get_task!(c.task.id).state == "integrating"
  end

  test "fresh merge check and review bind exact hash, complete output and original approval", c do
    {d, plan, original_check, original} = integrating(c)
    {merge, check} = merge_checked(d, plan, original_check, original)
    input = merge_review_input(d, plan, merge, check, original)

    for changed <- [
          Map.put(input, "candidate_commit", @candidate),
          Map.put(input, "output_hash", String.duplicate("f", 64)),
          Map.put(input, "merge_check_step_id", original_check.id),
          Map.put(input, "original_review_step_id", Ecto.UUID.generate())
        ] do
      assert {:error, :invalid_step} = Deliveries.begin_step(d.id, "merge_review", 1, changed)
      assert {:error, _} = raw_stage(d, "merge_review", changed)
    end

    reviewed =
      stage(d, "merge_review", 1, input, %{
        "candidate_commit" => merge.receipt["candidate_commit"],
        "report" => original.receipt["report"]
      })

    intent =
      integration_intent(
        d,
        merge.receipt["workspace"],
        merge.input["target_commit"],
        merge.receipt["candidate_commit"]
      )

    assert {:error, :invalid_intent} =
             Deliveries.set_integration_intent(
               d.id,
               Map.put(intent, "candidate", original_check.input["workspace"])
             )

    assert {:ok, _} = Deliveries.set_integration_intent(d.id, intent)

    assert {:error, :invalid_step} =
             Deliveries.begin_step(d.id, "publish", 1, %{
               "intent" => intent,
               "review_step_id" => original.id
             })

    assert {:error, _} =
             raw_stage(d, "publish", %{"intent" => intent, "review_step_id" => original.id})

    assert {:ok, pub} =
             Deliveries.begin_step(d.id, "publish", 1, %{
               "intent" => intent,
               "review_step_id" => reviewed.id
             })

    assert :ok = Deliveries.authorize_publication(d.id)

    assert {:ok, pub} =
             Deliveries.finish_step(
               pub.id,
               process_receipt(%{"candidate_commit" => intent["candidate_commit"]})
             )

    assert {:error, :missing_evidence} = Deliveries.authorize_publication(d.id)
    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "done")

    stage(
      d,
      "post_check",
      1,
      %{"intent" => intent, "publish_step_id" => pub.id, "config_hash" => d.config_hash},
      %{
        "candidate_commit" => intent["candidate_commit"],
        "output_complete" => true,
        "output_hash" => @hash
      }
    )

    assert {:ok, %{status: "done"}} = Deliveries.complete(d.id, "done")

    assert Enum.find(Deliveries.steps(d.id), &(&1.id == original.id)) == %{
             original
             | project_id: nil
           }
  end

  test "SQL cannot finalize an approved merge report containing issues, missing issues or non-arrays",
       c do
    {d, plan, original_check, original} = integrating(c)
    {merge, check} = merge_checked(d, plan, original_check, original)

    {:ok, reviewed} =
      Deliveries.begin_step(
        d.id,
        "merge_review",
        1,
        merge_review_input(d, plan, merge, check, original)
      )

    for issues <- [[%{"criterion" => "Saved criterion", "message" => "Still broken"}], nil, %{}] do
      report = Map.put(original.receipt["report"], "issues", issues)

      receipt =
        process_receipt(%{
          "candidate_commit" => merge.receipt["candidate_commit"],
          "report" => report
        })

      assert {:error, :invalid_receipt} = Deliveries.finish_step(reviewed.id, receipt)

      assert {:error, _} =
               Repo.query("UPDATE delivery_steps SET status='finished', receipt=? WHERE id=?", [
                 JSON.encode!(receipt),
                 reviewed.id
               ])
    end

    receipt =
      process_receipt(%{
        "candidate_commit" => merge.receipt["candidate_commit"],
        "report" => Map.delete(original.receipt["report"], "issues")
      })

    assert {:error, _} =
             Repo.query("UPDATE delivery_steps SET status='finished', receipt=? WHERE id=?", [
               JSON.encode!(receipt),
               reviewed.id
             ])

    intent =
      integration_intent(
        d,
        merge.receipt["workspace"],
        merge.input["target_commit"],
        merge.receipt["candidate_commit"]
      )

    assert {:error, :missing_evidence} = Deliveries.set_integration_intent(d.id, intent)
    assert {:error, :missing_evidence} = Deliveries.authorize_publication(d.id)
    refute Tasks.get_task!(c.task.id).state == "done"
  end

  test "persisted legacy review is revalidated before Ready or integration approval", c do
    {d, plan, check} = checked(c)
    {:ok, reviewed} = Deliveries.begin_step(d.id, "review", 1, review_input(d, plan, check))

    invalid = %{
      "verdict" => "approved",
      "summary" => "Inconsistent",
      "acceptance" => [
        %{"criterion" => "Saved criterion", "status" => "passed", "evidence" => "Checked"}
      ],
      "issues" => [%{"criterion" => "Saved criterion", "message" => "Still broken"}]
    }

    # The legacy receipt trigger allowed this; publication must revalidate persisted data.
    Repo.query!("UPDATE delivery_steps SET status='finished',receipt=? WHERE id=?", [
      JSON.encode!(process_receipt(%{"report" => invalid})),
      reviewed.id
    ])

    assert {:error, :missing_evidence} = Deliveries.complete(d.id, "ready_to_merge")

    assert {:error, :busy} =
             Deliveries.admit_integration(c.project.id, d.id, Ecto.UUID.generate())

    assert {:error, _} =
             Repo.query(
               "UPDATE deliveries SET status='ready_to_merge',cleanup='group_empty' WHERE id=?",
               [d.id]
             )

    refute Tasks.get_task!(c.task.id).state == "done"
  end

  defp integrating(c) do
    {d, plan, check} = checked(c)
    original = review(d, plan, check)
    {:ok, _} = Deliveries.complete(d.id, "ready_to_merge")
    {:ok, {:new, d}} = Deliveries.admit_integration(c.project.id, d.id, Ecto.UUID.generate())
    {d, plan, check, original}
  end

  defp rejected(c, finish? \\ true) do
    {d, plan, check} = checked(c)

    rejected =
      stage(d, "review", 1, review_input(d, plan, check), %{
        "candidate_commit" => @candidate,
        "report" => %{
          "verdict" => "changes_requested",
          "summary" => "Needs correction",
          "acceptance" => [
            %{
              "criterion" => "Saved criterion",
              "status" => "failed",
              "evidence" => "Still missing"
            }
          ],
          "issues" =>
            Enum.map(
              Map.get(c, :review_messages, ["Fix the missing behavior"]),
              &%{"criterion" => "Saved criterion", "message" => &1}
            )
        }
      })

    if finish? do
      {:ok, d} = Deliveries.complete(d.id, "blocked", "Review repair budget exhausted")
      assert {:ok, _} = Boss.Deliveries.Retry.parent(d)
      {d, plan, check, rejected}
    else
      {d, plan, check, rejected}
    end
  end

  defp merge_input(d, plan, check, original),
    do: %{
      "original_review_step_id" => original.id,
      "original_check_step_id" => check.id,
      "plan_step_id" => plan.id,
      "original_candidate" => @candidate,
      "original_base" => @base,
      "target_commit" => String.duplicate("d", 40),
      "workspace" => candidate_workspace(check.input["workspace"]["run_workspace"]),
      "config_hash" => d.config_hash,
      "spec_revision_id" => d.spec_revision_id
    }

  defp merge_checked(d, plan, original_check, original) do
    input = merge_input(d, plan, original_check, original)

    merge =
      stage(d, "merge", 1, input, %{
        "candidate_commit" => String.duplicate("e", 40),
        "workspace" => input["workspace"]
      })

    check =
      stage(
        d,
        "merge_check",
        1,
        %{
          "merge_step_id" => merge.id,
          "candidate_commit" => merge.receipt["candidate_commit"],
          "target_commit" => input["target_commit"],
          "workspace" => input["workspace"],
          "config_hash" => d.config_hash,
          "spec_revision_id" => d.spec_revision_id
        },
        %{
          "candidate_commit" => merge.receipt["candidate_commit"],
          "output_complete" => true,
          "output_hash" => @hash
        }
      )

    {merge, check}
  end

  defp merge_review_input(d, plan, merge, check, original),
    do: %{
      "merge_step_id" => merge.id,
      "merge_check_step_id" => check.id,
      "original_review_step_id" => original.id,
      "plan_step_id" => plan.id,
      "candidate_commit" => merge.receipt["candidate_commit"],
      "target_commit" => merge.input["target_commit"],
      "original_base" => @base,
      "config_hash" => d.config_hash,
      "spec_revision_id" => d.spec_revision_id,
      "input_hash" => @hash,
      "output_hash" => @hash
    }

  defp integration_intent(d, candidate, base, sha),
    do: %{
      "delivery_id" => d.id,
      "candidate" => candidate,
      "base_commit" => base,
      "candidate_commit" => sha,
      "repo_path" => d.intent["repo_path"],
      "base_branch" => d.intent["base_branch"]
    }

  defp candidate_workspace(workspace) do
    id = Ecto.UUID.generate()

    %{
      "check_id" => id,
      "path" => "/checks/" <> id,
      "ref" => "refs/boss/checks/" <> id,
      "run_workspace" => workspace
    }
  end

  defp raw_stage(d, kind, input, cycle \\ nil) do
    number = length(Deliveries.steps(d.id)) + 1

    Repo.query(
      "INSERT INTO delivery_steps(id,delivery_id,number,kind,cycle,input,inserted_at,updated_at) VALUES(?,?,?,?,?,?,CURRENT_TIMESTAMP,CURRENT_TIMESTAMP)",
      [Ecto.UUID.generate(), d.id, number, kind, cycle || d.cycle, JSON.encode!(input)]
    )
  end

  defp process_receipt(attrs),
    do:
      Map.merge(
        %{
          "status" => "finished",
          "cleanup" => "group_empty",
          "exit_kind" => "exit",
          "exit_code" => 0,
          "eof" => %{"stdout" => true, "stderr" => true}
        },
        attrs
      )

  defp checked(c) do
    {:ok, {:new, d}} =
      case Map.fetch(c, :autonomy_version) do
        {:ok, version} ->
          Deliveries.admit(
            c.project.id,
            c.task.id,
            Ecto.UUID.generate(),
            "true",
            "codex",
            false,
            version
          )

        :error when is_map_key(c, :claimed_delivery) ->
          {:ok, {:new, c.claimed_delivery}}

        :error ->
          Deliveries.admit(c.project.id, c.task.id, Ecto.UUID.generate(), "true")
      end

    d =
      if d.routing_version == 2 do
        {:ok, saved} = Deliveries.set_model_catalog(d.id, @catalog)
        saved
      else
        d
      end

    intent = %{
      "run_id" => d.id,
      "project_id" => to_string(c.project.id),
      "repo_path" => c.project.root_path,
      "git_common_dir" => c.project.git_common_dir,
      "base_branch" => c.project.base_branch,
      "base_commit" => @base
    }

    {:ok, d} = Deliveries.set_intent(d.id, intent)

    plan =
      stage(d, "plan", 0, %{"workspace" => intent}, %{
        "report" => %{
          "summary" => "Plan",
          "steps" => ["Implement"],
          "acceptance" => ["Saved criterion"]
        }
      })

    implementation =
      stage(d, "implement", 1, %{"plan_step_id" => plan.id}, %{
        "workspace" => intent,
        "head_commit" => @base
      })

    candidate = candidate_workspace(intent)

    snapshot =
      stage(d, "snapshot", 1, %{"implementation_step_id" => implementation.id}, %{
        "workspace" => candidate,
        "candidate_commit" => @candidate
      })

    check =
      stage(
        d,
        "check",
        1,
        %{
          "snapshot_step_id" => snapshot.id,
          "workspace" => candidate,
          "candidate_commit" => @candidate,
          "config_hash" => d.config_hash
        },
        %{"output_complete" => true, "output_hash" => @hash}
      )

    {d, plan, check}
  end

  defp review_input(d, plan, check),
    do: %{
      "plan_step_id" => plan.id,
      "check_step_id" => check.id,
      "workspace" => check.input["workspace"],
      "candidate_commit" => @candidate,
      "config_hash" => d.config_hash,
      "original_base" => @base,
      "input_hash" => @hash
    }

  defp review(d, plan, check, criterion \\ "Saved criterion") do
    stage(d, "review", 1, review_input(d, plan, check), %{
      "report" => %{
        "verdict" => "approved",
        "summary" => "Verified",
        "acceptance" => [
          %{"criterion" => criterion, "status" => "passed", "evidence" => "Checked"}
        ],
        "issues" => []
      }
    })
  end

  defp stage(d, kind, cycle, input, receipt) do
    input =
      Map.merge(
        %{"spec_revision_id" => d.spec_revision_id, "config_hash" => d.config_hash},
        input
      )

    assert {:ok, step} = Deliveries.begin_step(d.id, kind, cycle, input)

    assert {:ok, step} =
             Deliveries.finish_step(
               step.id,
               Map.merge(
                 %{
                   "status" => "finished",
                   "cleanup" => "group_empty",
                   "exit_kind" => "exit",
                   "exit_code" => 0,
                   "eof" => %{"stdout" => true, "stderr" => true}
                 },
                 receipt
               )
             )

    step
  end
end
