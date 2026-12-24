defmodule Boss.IntakeStartPolicyTest do
  use Boss.DataCase, async: false
  alias Boss.Repo
  alias Boss.Agents.{Detections, Roles}
  alias Boss.Projects.{ImplementerPoolItem, Intake, Project}

  setup do
    project =
      Repo.insert!(%Project{
        name: "Policy",
        root_path: "/policy",
        git_common_dir: "/policy/.git",
        specs_path: "/policy/docs",
        base_branch: "main",
        intake_mode: "documentation"
      })

    %{project: project}
  end

  test "a recoverable malformed plan cannot send the brief to a different Analytic", %{
    project: project
  } do
    role = configure_planners(["claude", "cursor"])
    request = admit_planning(project)
    :ok = pin_workspace(request, project)
    assert {:ok, first} = Intake.begin_attempt(request.id)
    assert first.model_profile["model"] == "claude"
    assert {:ok, _} = Intake.finish_attempt(first.id, invalid_report())
    assert {:ok, _} = Roles.assign(role.id, ["cursor"])
    assert {:ok, second} = Intake.begin_attempt(request.id)
    assert second.model_profile == first.model_profile
    assert second.previous_attempt_id == first.id
  end

  test "a role edit after Start cannot replace the planner before workspace preparation", %{
    project: project
  } do
    role = configure_planners(["claude"])
    request = admit_planning(project)
    assert {:ok, _} = Roles.assign(role.id, [])
    assert :ok = pin_workspace(request, project)
    assert {:ok, first} = Intake.begin_attempt(request.id)
    assert first.model_profile["model"] == "claude"
  end

  test "SQLite rejects a different provider before even the first attempt", %{project: project} do
    configure_planners(["claude"])
    request = admit_planning(project)
    :ok = pin_workspace(request, project)

    assert {:error, _} =
             Repo.query(
               """
               INSERT INTO project_intake_attempts(id,request_id,number,source_base,model_profile,status,receipt,inserted_at,updated_at)
               VALUES(?,?,1,?,?,'running','{}',CURRENT_TIMESTAMP,CURRENT_TIMESTAMP)
               """,
               [
                 Ecto.UUID.generate(),
                 request.id,
                 String.duplicate("a", 40),
                 JSON.encode!(%{model: "cursor", reasoning_effort: "high"})
               ]
             )

    assert Intake.attempts(request.id) == []
  end

  test "an assigned alternative cannot waive a saved Codex catalog requirement", %{
    project: project
  } do
    request = admit_planning(project)
    configure_planners(["claude"])
    assert Intake.planner(Intake.get_request(request.id)) == "codex"
    assert {:error, :catalog_invalid} = pin_workspace(request, project)
    assert Intake.attempts(request.id) == []
  end

  defp configure_planners(ids) do
    Detections.save_scan(
      for id <- [:claude, :cursor] do
        %{
          id: id,
          name: Atom.to_string(id),
          path: "/tools/#{id}",
          version: "1.0.0",
          probe_status: :ok,
          auth_status: :configured,
          capabilities: %{},
          errors: [],
          models: []
        }
      end
    )

    role = Enum.find(Roles.list(), &(&1.kind == "analytic"))
    {:ok, _} = Roles.assign(role.id, ids)
    role
  end

  defp admit_planning(project) do
    {:ok, {:new, request}} =
      Intake.admit(project.id, Ecto.UUID.generate(), "true", "codex", false, false)

    request
  end

  defp pin_workspace(r, project) do
    Intake.pin(r.id, %{
      "project_id" => to_string(project.id),
      "run_id" => r.id,
      "repo_path" => project.root_path,
      "git_common_dir" => project.git_common_dir,
      "base_branch" => "main",
      "base_commit" => String.duplicate("a", 40),
      "path" => project.root_path <> "/work",
      "branch" => "boss/" <> r.id
    })
  end

  defp invalid_report do
    %{
      "status" => "failed",
      "cleanup" => "group_empty",
      "outcome" => "invalid_report",
      "exit_kind" => "exit",
      "exit_code" => 0,
      "signal" => nil,
      "eof" => %{"stdout" => true, "stderr" => true},
      "usage" => %{},
      "error_class" => nil,
      "report_bytes" => 120,
      "validation_code" => "invalid_dependencies",
      "plan_hash" => nil
    }
  end

  for parallel <- [false, true], loop <- [false, true] do
    @parallel parallel
    @loop loop
    test "first Start pins loop #{loop} with parallel pool #{parallel} and verifies replay", %{
      project: project
    } do
      if @parallel do
        for {model, position} <- [{"first", 0}, {"second", 1}] do
          Repo.insert!(%ImplementerPoolItem{
            project_id: project.id,
            agent_id: "codex",
            model_id: model,
            binding_tag: model,
            position: position
          })
        end
      end

      id = Ecto.UUID.generate()
      assert {:ok, {:new, r}} = Intake.admit(project.id, id, "true", "codex", false, @loop)
      assert Intake.policy(r.id) == %{version: 1, spec_loop: @loop, parallel: @parallel}
      assert Intake.latest(project.id).start_policy == r.start_policy
      Repo.delete_all(ImplementerPoolItem)

      assert {:ok, {:existing, replay}} =
               Intake.admit(project.id, id, "true", "codex", true, @loop)

      assert replay.start_policy == r.start_policy

      assert {:error, :idempotency_conflict} =
               Intake.admit(project.id, id, "true", "codex", true, !@loop)

      assert {:error, _} =
               Repo.query("UPDATE project_intakes SET start_policy=NULL WHERE id=?", [r.id])
    end
  end

  test "replan requires a completed previous brief and fresh Start cannot replay a replan UUID",
       %{project: project} do
    id = Ecto.UUID.generate()
    previous = Ecto.UUID.generate()

    assert {:error, :replan_unavailable} =
             Intake.admit(project.id, id, "true", "codex", false, false, previous)

    assert Intake.latest(project.id) == nil
    assert {:ok, {:new, _request}} = Intake.admit(project.id, id, "true", "codex", false, false)

    assert {:error, :idempotency_conflict} =
             Intake.admit(project.id, id, "true", "codex", false, false, previous)
  end

  test "conflicting task and batch requests for the whole brief save no new intent", %{project: p} do
    assert {:ok, {:new, request}} =
             Intake.admit(p.id, Ecto.UUID.generate(), "mix test", "claude", false, false)

    assert {:ok, %{task: task, revision: revision}} =
             Boss.Projects.record_spec(p.id, %{
               relative_path: "gate.md",
               title: "Gate",
               original_text: "# Gate"
             })

    Repo.query!(
      "INSERT INTO project_brief_tasks(task_id,intake_id,source_revision_id,documents) VALUES (?,?,?,?)",
      [task.id, request.id, revision.id, JSON.encode!(%{"brief.md" => "# Gate"})]
    )

    for {command, reviewer} <- [{"", "claude"}, {"mix test", "codex"}] do
      assert {:error, :brief_policy_mismatch} =
               Boss.Deliveries.Queue.admit(p.id, task.id, Ecto.UUID.generate(), command, reviewer)

      assert {:error, :brief_policy_mismatch} =
               Boss.Deliveries.Autopilot.admit(
                 p.id,
                 Ecto.UUID.generate(),
                 [task.id],
                 command,
                 reviewer
               )
    end

    assert Boss.Deliveries.Queue.list(p.id, task.id) == []
    assert {:ok, nil} = Boss.Deliveries.Autopilot.current(p.id)
  end

  test "fresh documentation Start requires a real command and saves no intent on refusal", %{
    project: project
  } do
    id = Ecto.UUID.generate()

    assert {:error, :brief_check_required} =
             Intake.admit(project.id, id, " ", "codex", false, false)

    assert Intake.latest(project.id) == nil
  end
end
