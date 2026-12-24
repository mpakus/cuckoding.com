defmodule BossWeb.AutopilotLiveTest do
  use BossWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  alias Boss.{Deliveries, Projects, Repo, Runs, Tasks}
  alias Boss.Deliveries.Autopilot, as: Engine
  alias Boss.Runs.Manager
  alias BossWeb.{Autopilot, ManagerFixture}

  setup %{conn: conn} do
    owner = self()
    original = :sys.get_state(Manager)
    assert original.active == %{}

    :sys.replace_state(Manager, fn state ->
      %{state | delivery_worker: fn delivery, _, manager -> hold(owner, delivery, manager) end}
    end)

    on_exit(fn -> ManagerFixture.restore(original, [:delivery_worker]) end)

    project = project("Autopilot UI")
    first = task(project, "First")
    second = task(project, "Second")
    conn = %{conn | host: "127.0.0.1", port: 4002}
    %{conn: conn, project: project, first: first, second: second}
  end

  test "opening and editing is read-only; explicit Start pins the whole current Backlog", c do
    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    assert has_element?(view, "#autopilot-content[hidden]")
    refute has_element?(view, "#autopilot-form input[type=checkbox]")
    assert has_element?(view, "#autopilot-selection-count", "2 eligible unfinished tasks")
    view |> element("#project-autopilot") |> render_click()
    assert has_element?(view, "#open-autopilot[aria-expanded=true]")
    refute has_element?(view, "#autopilot-content[hidden]")
    assert has_element?(view, "#autopilot-authorization", "automatic integration")
    assert has_element?(view, "#autopilot-provider-help", "may incur charges")

    params = params()
    view |> form("#autopilot-form", params) |> render_change()
    refute has_element?(view, "#start-autopilot[disabled]")
    assert {:ok, nil} = Engine.current(c.project.id)
    assert Repo.aggregate(Deliveries.Delivery, :count) == 0

    view |> form("#autopilot-form", params) |> render_submit()
    assert_receive {:started, _, _}, 1_500
    settle(view)
    assert {:ok, batch} = Engine.current(c.project.id)
    assert Enum.map(batch.items, & &1.task_id) == [c.first.task.id, c.second.task.id]
    assert batch.check_config["argv"] == ["mix", "test"]
    assert batch.reviewer == "codex"
    assert has_element?(view, "#autopilot-status", "Running")
    assert has_element?(view, "#autopilot-item-#{c.first.task.id}", "First")
    assert has_element?(view, "#autopilot-item-#{c.second.task.id}", "Second")
    assert Repo.aggregate(Deliveries.Delivery, :count) == 1
    assert Repo.aggregate(Runs.Run, :count) == 0

    {:ok, reopened, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(reopened)
    assert has_element?(reopened, "#autopilot-status", "Running")
    refute has_element?(reopened, "#autopilot-content[hidden]")
    assert Repo.aggregate(Deliveries.Delivery, :count) == 1
  end

  test "Pause and Resume are shared across tabs; Stop cancels active work and the selection", c do
    {:ok, first, _} = live(c.conn, "/projects/#{c.project.id}")
    {:ok, second, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(first)
    settle(second)
    first |> element("#open-autopilot") |> render_click()
    first |> form("#autopilot-form", params()) |> render_submit()
    assert_receive {:started, worker, _}, 1_500
    settle(first)
    settle(second)
    first |> element("#pause-autopilot") |> render_click()
    settle(first)
    settle(second)
    assert has_element?(second, "#autopilot-status", "Paused")
    assert Process.alive?(worker)
    refute_receive {:started, _, _}, 100

    first |> element("#resume-autopilot") |> render_click()
    settle(first)
    settle(second)
    assert has_element?(second, "#autopilot-status", "Running")
    first |> element("#stop-autopilot") |> render_click()
    assert_receive {:finished, _}, 1_500
    settle(first)
    settle(second)
    assert has_element?(second, "#autopilot-status", "Cancelled")
    assert {:ok, %{status: "cancelled"}} = Engine.current(c.project.id)
    refute_receive {:started, _, _}, 100
    assert Repo.aggregate(Deliveries.Delivery, :count) == 1
  end

  test "submitted task IDs cannot replace the complete project Backlog", c do
    outsider = task(project("Other"), "Outside")
    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()

    view
    |> element("#autopilot-form")
    |> render_submit(Map.put(params(), "tasks", [to_string(outsider.task.id)]))

    assert_receive {:started, _, _}, 1_500
    settle(view)
    assert {:ok, batch} = Engine.current(c.project.id)
    assert Enum.map(batch.items, & &1.task_id) == [c.first.task.id, c.second.task.id]
    assert Repo.aggregate(Deliveries.Delivery, :count) == 1
  end

  test "empty Backlog and tasks outside New never receive automatic authorization", c do
    for task <- [c.first.task, c.second.task] do
      assert {:ok, _} =
               Tasks.transition(task.id, %{
                 action: "cancel",
                 expected_version: 0,
                 command_id: Ecto.UUID.generate(),
                 reason: "User cancelled"
               })
    end

    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()
    assert has_element?(view, "#start-autopilot[disabled]")
    assert has_element?(view, "#autopilot-selection-count", "0 eligible unfinished tasks")
    view |> element("#autopilot-form") |> render_submit(params())
    assert has_element?(view, "#autopilot-error", "requires 1–256 eligible unfinished tasks")
    assert {:ok, nil} = Engine.current(c.project.id)
    assert Repo.aggregate(Deliveries.Delivery, :count) == 0
  end

  test "failed tasks appear as explicit new retries without changing historical workflows", c do
    failures =
      for saved <- [c.first, c.second] do
        {:ok, {:new, delivery}} =
          Deliveries.admit(c.project.id, saved.task.id, Ecto.UUID.generate(), "true")

        {:ok, failed} =
          Deliveries.complete(delivery.id, "failed", "Task-specific fixture failure")

        failed
      end

    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()
    assert has_element?(view, "#autopilot-selection-count", "2 eligible unfinished tasks")
    assert has_element?(view, "#autopilot-task-#{c.first.task.id}", "Retry · Failed")
    assert has_element?(view, "#autopilot-authorization", "does not resume an earlier batch")
    assert Repo.aggregate(Deliveries.Delivery, :count) == 2

    view |> form("#autopilot-form", params()) |> render_submit()
    assert_receive {:started, _, _}, 1_500
    settle(view)
    assert {:ok, batch} = Engine.current(c.project.id)
    assert batch.routing_version == 2
    assert Enum.map(batch.items, & &1.task_id) == [c.first.task.id, c.second.task.id]
    assert Enum.map(failures, &Repo.get!(Deliveries.Delivery, &1.id)) == failures
    assert Repo.aggregate(Deliveries.Delivery, :count) == 3
  end

  test "Autopilot automatically pins the project's bound Reviewer role without a redundant dropdown",
       c do
    Boss.Agents.Detections.save_scan([
      %{
        id: :cursor,
        name: "Cursor Agent",
        path: "/tools/agent",
        version: "1.0.0",
        probe_status: :ok,
        auth_status: :configured,
        capabilities: %{},
        errors: []
      },
      %{
        id: :claude,
        name: "Claude Code",
        path: "/tools/claude",
        version: "1.0.0",
        probe_status: :ok,
        auth_status: :configured,
        capabilities: %{},
        errors: []
      }
    ])

    reviewer = Enum.find(Boss.Agents.Roles.list(), &(&1.kind == "reviewer"))
    assert {:ok, _} = Boss.Agents.Roles.assign(reviewer.id, ["cursor", "claude"])
    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()
    refute has_element?(view, "#autopilot-reviewer")
    assert has_element?(view, "#autopilot-bound-reviewer", "Cursor Agent")

    view
    |> form("#autopilot-form", %{"command" => "mix test"})
    |> render_submit()

    assert_receive {:started, _, _}, 1_500
    settle(view)
    assert {:ok, batch} = Engine.current(c.project.id)
    assert batch.reviewer == "cursor"
    assert has_element?(view, "#autopilot-flow[phx-hook='AutopilotFlowCanvas']")
    assert has_element?(view, "#autopilot-flow-canvas[phx-update='ignore']")
    assert has_element?(view, "#autopilot-pixel-#{c.first.task.id}")

    {:ok, reopened, _} = live(c.conn, "/projects/#{c.project.id}/tasks/#{c.second.task.id}")
    settle(reopened)
    assert has_element?(reopened, "#delivery-reviewer option[value='cursor'][selected]")
  end

  test "invalid check commands produce a recoverable error without authorizing the Backlog", c do
    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()

    view
    |> form("#autopilot-form", Map.put(params(), "command", "mix 'unterminated"))
    |> render_submit()

    settle(view)
    assert has_element?(view, "#autopilot-error", "valid check command")
    assert has_element?(view, "#autopilot-task-#{c.first.task.id}", "First")
    refute has_element?(view, "#autopilot-form fieldset[disabled]")
    assert {:ok, nil} = Engine.current(c.project.id)
  end

  test "reload restores the exact whole-brief check and reviewer before retry", c do
    {:ok, socket} = Autopilot.mount(%Phoenix.LiveView.Socket{})

    socket =
      Phoenix.Component.assign(socket,
        project: c.project,
        entries: [%{task_id: 12, state: "blocked", missing: false}],
        supported: true,
        generation: 1
      )

    intake = %{
      status: "finished",
      brief_task: %{id: 12, state: "blocked"},
      check_text: "mix   test",
      reviewer: "claude"
    }

    {:noreply, restored} =
      Autopilot.handle_async({:load, 1}, {:ok, {{:ok, nil}, intake, {:ok, [12]}}}, socket)

    assert restored.assigns.text == "mix   test"
    assert restored.assigns.reviewer == "claude"

    {:noreply, edited} =
      Autopilot.handle_event("edit", %{"command" => "", "reviewer" => "codex"}, restored)

    assert edited.assigns.text == "mix   test"
    assert edited.assigns.reviewer == "claude"

    for forged <- [%{"command" => ""}, %{"reviewer" => "codex"}] do
      {:noreply, refused} = Autopilot.handle_event("start", forged, edited)
      assert refused.assigns.error =~ "original documentation Start"
      assert refused.assigns.pending == nil
    end

    pool =
      for position <- [0, 1] do
        Repo.insert!(%Projects.ImplementerPoolItem{
          project_id: c.project.id,
          agent_id: "codex",
          model_id: "model-#{position}",
          binding_tag: "member-#{position}",
          position: position
        })
      end

    {:noreply, started} = Autopilot.handle_event("start", %{"spec_loop" => "false"}, edited)

    assert %{
             kind: :start,
             tasks: [12],
             text: "mix   test",
             reviewer: "claude",
             parallel: true,
             spec_loop: false
           } = started.assigns.pending

    Enum.each(pool, &Repo.delete!/1)
    assert Projects.RoleBindings.implementer_pool_size(c.project.id) == 1

    {:noreply, retried} =
      Autopilot.handle_event("retry", %{}, Phoenix.Component.assign(started, acting: false))

    assert retried.assigns.pending == started.assigns.pending
  end

  test "a published brief shows the exact commit, coverage and only recorded models", c do
    {socket, _, batch} = uncertain_start(c)
    sha = String.duplicate("a", 40)

    for reviewer <- ["review-model", nil] do
      gate = %{
        id: 12,
        state: "done",
        implementation_total: 0,
        implementation_done: 0,
        publication: %{
          commit: sha,
          coverage: 5,
          implementer_model: "writer-model",
          reviewer_model: reviewer
        }
      }

      intake = %{status: "finished", batch_id: batch.id, brief_task: gate}
      saved = %{batch | status: "completed"}

      {:noreply, loaded} =
        Autopilot.handle_async({:load, 3}, {:ok, {{:ok, saved}, intake, {:ok, []}}}, socket)

      dom = render_component(&Autopilot.render/1, loaded.assigns) |> LazyHTML.from_document()
      progress = dom |> LazyHTML.query("#autopilot-brief-progress") |> LazyHTML.text()
      result = dom |> LazyHTML.query("#autopilot-brief-publication") |> LazyHTML.text()
      assert progress =~ "No implementation tasks planned"
      assert result =~ "5 source ranges"
      assert result =~ "Checks and postchecks passed"
      assert result =~ "Implementation model writer-model"
      assert result =~ "Review model review-model" == is_binary(reviewer)
      assert dom |> LazyHTML.query("#autopilot-brief-commit") |> LazyHTML.text() == sha
    end
  end

  test "unknown outcomes freeze the original UUID and inputs instead of silently changing authorization" do
    request = %{
      kind: :start,
      id: Ecto.UUID.generate(),
      tasks: [10],
      text: "mix test",
      reviewer: "claude"
    }

    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        pending: request,
        project: nil,
        acting: true,
        error: nil,
        selected: ["10"],
        text: "mix test",
        reviewer: "claude"
      }
    }

    {:noreply, uncertain} =
      Autopilot.handle_async({:action, request.id}, {:exit, :timeout}, socket)

    assert uncertain.assigns.pending == request
    assert uncertain.assigns.acting == false
    assert uncertain.assigns.error =~ "Retry the same saved"

    {:noreply, frozen} =
      Autopilot.handle_event(
        "edit",
        %{"tasks" => ["20"], "command" => "false", "reviewer" => "codex"},
        uncertain
      )

    assert frozen.assigns.pending.tasks == [10]
    assert frozen.assigns.text == "mix test"
    assert frozen.assigns.reviewer == "claude"
    assert frozen.assigns.pending == request
  end

  test "a read begun before an action cannot replace its newer saved status" do
    batch = %{id: "latest", status: "running"}
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, generation: 3, batch: batch}}
    {:noreply, same} = Autopilot.handle_async({:load, 2}, {:ok, {:ok, nil}}, socket)
    assert same.assigns.batch == batch
  end

  test "a matching persisted Start restores controls after an unknown reply", c do
    {socket, request, batch} = uncertain_start(c)

    for status <- ~w(running paused blocked completed cancelled) do
      saved = %{batch | status: status}

      {:noreply, confirmed} =
        Autopilot.handle_async({:load, 3}, {:ok, {:ok, saved}}, socket)

      assert confirmed.assigns.batch == saved
      assert confirmed.assigns.pending == nil
      assert confirmed.assigns.error == nil
      refute confirmed.assigns.command == request.id

      if status == "running" do
        html = render_component(&Autopilot.render/1, confirmed.assigns)

        assert html
               |> LazyHTML.from_document()
               |> LazyHTML.query("#stop-autopilot:not([disabled])")
               |> Enum.count() == 1
      end

      {:noreply, late} =
        Autopilot.handle_async({:action, request.id}, {:ok, {:error, :busy}}, confirmed)

      assert late.assigns == confirmed.assigns
    end
  end

  test "Autopilot keeps an approved candidate awaiting integration until published Done", c do
    dom = flow_fixture(c, [{"ready_to_merge", []}, {"done", []}])
    assert LazyHTML.text(LazyHTML.query(dom, "#autopilot-counts")) =~ "done 1"
    assert LazyHTML.text(LazyHTML.query(dom, "#autopilot-counts")) =~ "awaiting integration 1"

    assert [%{"state" => "ready", "label" => "Awaiting integration"}, %{"state" => "done"}] =
             flow_data(dom)["items"]

    assert Enum.count(
             LazyHTML.query(dom, "#autopilot-pixel-#{c.first.task.id}[data-state=ready]")
           ) == 1
  end

  test "Autopilot does not describe a verified delivery using an earlier CLI receipt", c do
    success = %{
      kind: "review",
      status: "finished",
      note: "Codex finished. Changes are unverified."
    }

    dom =
      flow_fixture(c, [
        {"done",
         [
           success,
           %{kind: "publish", status: "finished"},
           %{kind: "post_check", status: "finished"}
         ]},
        {"ready_to_merge", [success]}
      ])

    assert [%{"note" => nil}, %{"note" => nil}] = flow_data(dom)["items"]
    pixel = LazyHTML.query(dom, "#autopilot-pixel-#{c.first.task.id}")
    assert LazyHTML.attribute(pixel, "title") == ["Done"]
    assert LazyHTML.attribute(pixel, "aria-label") == ["1. #{c.first.task.title}. Done"]
  end

  test "Autopilot keeps the current failure reason and drops it once rework starts", c do
    failure = %{kind: "implement", status: "failed", note: "Implementation timed out."}

    dom =
      flow_fixture(c, [
        {"failed", [failure]},
        {"planning", [failure, %{kind: "resolve", status: "running"}]}
      ])

    assert [%{"note" => "Implementation timed out."}, %{"note" => nil}] = flow_data(dom)["items"]
  end

  test "Autopilot links an attention task while a peer actively diagnoses its work", c do
    for status <- ~w(needs_input blocked failed interrupted) do
      dom =
        flow_fixture(c, [
          {"planning", [%{kind: "resolve", status: "running"}]},
          {status, [%{kind: "review", status: "finished"}]}
        ])

      link = LazyHTML.query(dom, "#autopilot-attention-link")

      assert LazyHTML.attribute(link, "href") == [
               "/projects/#{c.project.id}/tasks/#{c.second.task.id}"
             ]

      stages = Map.new(flow_data(dom)["stages"], &{&1["id"], &1["state"]})
      assert stages["resolve"] == "current"
      assert stages["review"] == "failed"
      assert stages["plan"] == "waiting"
      assert LazyHTML.text(link) =~ c.second.task.title
      assert LazyHTML.text(LazyHTML.query(dom, "#autopilot-counts")) =~ "active 1"

      assert [
               %{"stage" => "resolve", "state" => "current"},
               %{"stage" => "review", "state" => "failed"}
             ] =
               flow_data(dom)["items"]
    end
  end

  defp flow_fixture(c, statuses) do
    {socket, _, batch} = uncertain_start(c)

    items =
      Enum.zip([c.first.task, c.second.task], statuses)
      |> Enum.with_index()
      |> Enum.map(fn {{task, {status, stages}}, index} ->
        %{
          position: index,
          title: task.title,
          task_id: task.id,
          request_status: "started",
          delivery_status: status,
          stages: stages
        }
      end)

    {:noreply, confirmed} =
      Autopilot.handle_async({:load, 3}, {:ok, {:ok, %{batch | items: items}}}, socket)

    render_component(&Autopilot.render/1, confirmed.assigns) |> LazyHTML.from_document()
  end

  defp flow_data(dom) do
    dom
    |> LazyHTML.query("#autopilot-flow")
    |> LazyHTML.attribute("data-flow")
    |> hd()
    |> JSON.decode!()
  end

  test "an eligible-selection read failure still confirms the saved Start and restores Stop", c do
    {socket, request, batch} = uncertain_start(c)

    {:noreply, confirmed} =
      Autopilot.handle_async(
        {:load, 3},
        {:ok, {{:ok, batch}, nil, {:error, :storage_error}}},
        socket
      )

    assert confirmed.assigns.batch == batch
    assert confirmed.assigns.pending == nil
    refute confirmed.assigns.command == request.id
    refute confirmed.assigns.loaded
    assert confirmed.assigns.eligible_task_ids == []
    assert confirmed.assigns.error =~ "Could not load eligible tasks"
    html = render_component(&Autopilot.render/1, confirmed.assigns)

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query("#stop-autopilot:not([disabled])")
           |> Enum.count() == 1
  end

  test "unrelated or mismatched reads preserve the original uncertain Start", c do
    {socket, request, batch} = uncertain_start(c)

    for saved <- [
          nil,
          Map.delete(batch, :loop_cfg),
          %{batch | loop_cfg: %{}},
          %{batch | command_id: Ecto.UUID.generate()},
          %{batch | project_id: c.project.id + 1},
          %{batch | task_ids: Enum.reverse(batch.task_ids)},
          %{batch | reviewer: "codex"},
          %{batch | config_hash: "other"},
          %{batch | check_config: Map.put(batch.check_config, "timeout_ms", 1)},
          %{batch | check_config: nil}
        ] do
      {:noreply, uncertain} =
        Autopilot.handle_async({:load, 3}, {:ok, {:ok, saved}}, socket)

      assert uncertain.assigns.pending == request
      assert uncertain.assigns.error == socket.assigns.error
      assert uncertain.assigns.command == request.id
    end

    {:noreply, stale} = Autopilot.handle_async({:load, 2}, {:ok, {:ok, batch}}, socket)
    assert stale.assigns == socket.assigns

    for changed <- [
          Map.delete(request, :parallel),
          Map.delete(request, :spec_loop),
          %{request | id: nil},
          %{request | tasks: "all"},
          %{request | text: nil},
          %{request | reviewer: :claude},
          %{request | kind: :pause},
          %{request | kind: :resume},
          %{request | kind: :cancel}
        ] do
      original = %{socket | assigns: %{socket.assigns | pending: changed}}

      {:noreply, uncertain} =
        Autopilot.handle_async({:load, 3}, {:ok, {:ok, batch}}, original)

      assert uncertain.assigns.pending == changed
      assert uncertain.assigns.command == request.id
    end
  end

  test "an uncertain Start only resolves with the originally requested loop and parallel settings",
       c do
    {socket, request, _} = uncertain_start(c)

    assert {:ok, batch} =
             Engine.admit(
               c.project.id,
               request.id,
               request.tasks,
               request.text,
               request.reviewer,
               false,
               nil,
               parallel: true,
               spec_loop: false
             )

    for {parallel, loop} <- [{true, true}, {false, false}, {true, false}] do
      pending = Map.merge(request, %{parallel: parallel, spec_loop: loop})
      original = %{socket | assigns: %{socket.assigns | pending: pending}}
      {:noreply, loaded} = Autopilot.handle_async({:load, 3}, {:ok, {:ok, batch}}, original)

      if parallel and not loop do
        assert loaded.assigns.pending == nil
        refute loaded.assigns.command == request.id
      else
        assert loaded.assigns.pending == pending
        assert loaded.assigns.command == request.id
      end
    end
  end

  test "an unknown action drains a refresh without retrying Start", c do
    {socket, request, _} = uncertain_start(c)

    socket = %{
      socket
      | assigns: %{socket.assigns | acting: true, loading: false, load_again: true}
    }

    {:noreply, uncertain} =
      Autopilot.handle_async({:action, request.id}, {:exit, :timeout}, socket)

    assert uncertain.assigns.pending == request
    assert uncertain.assigns.acting == false
    assert uncertain.assigns.loading == true
    assert uncertain.assigns.load_again == false
    assert uncertain.assigns.generation == 4
    assert uncertain.assigns.command == request.id
    assert uncertain.assigns.error =~ "Retry the same saved"

    {:noreply, unread} =
      Autopilot.handle_async({:load, 4}, {:exit, :timeout}, uncertain)

    assert unread.assigns.pending == request
    assert unread.assigns.generation == 4
    assert unread.assigns.loading == false
    assert unread.assigns.load_again == false
    assert {:ok, nil} = Engine.current(c.project.id)
    assert Repo.aggregate(Deliveries.Delivery, :count) == 0
  end

  test "unchanged project renders preserve an unsaved command", c do
    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()
    view |> form("#autopilot-form", params()) |> render_change()
    Runs.broadcast(%{project_id: c.project.id})
    settle(view)
    assert has_element?(view, "#autopilot-task-#{c.first.task.id}", "First")
    assert has_element?(view, "#autopilot-command[value='mix test']")
    assert {:ok, nil} = Engine.current(c.project.id)
  end

  test "restart pause updates the open panel without a page reload", c do
    {:ok, _} =
      Engine.admit(
        c.project.id,
        Ecto.UUID.generate(),
        [c.first.task.id, c.second.task.id],
        "true",
        "codex"
      )

    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    assert has_element?(view, "#autopilot-status", "Running")
    assert {:ok, [_]} = Engine.pause_on_restart()
    settle(view)
    assert has_element?(view, "#autopilot-status", "Paused")
    assert has_element?(view, "#resume-autopilot")
    refute_receive {:started, _, _}, 30
  end

  test "a fresh Start releases managed unknown cleanup elsewhere without replaying it", c do
    other = project("Other project")
    saved = task(other, "Other task")

    {:ok, {:new, delivery}} =
      Deliveries.admit(other.id, saved.task.id, Ecto.UUID.generate(), "true")

    {:ok, interrupted} = Deliveries.interrupt(delivery.id)
    assert interrupted.status == "interrupted"
    assert interrupted.cleanup == "unknown"
    assert interrupted.autonomy_version == 1

    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()
    view |> form("#autopilot-form", params()) |> render_submit()
    assert_receive {:started, _, started_id}, 1_500
    refute started_id == interrupted.id
    settle(view)

    released = Repo.get!(Deliveries.Delivery, interrupted.id)
    assert released.status == "blocked"
    assert released.cleanup == "group_empty"
    assert released.reason =~ "Execution stopped without a final receipt"
    assert released.reason =~ "no stage was replayed"
    assert Repo.get!(Tasks.Task, saved.task.id).state == "interrupted"
    assert {:ok, %{status: "running"}} = Engine.current(c.project.id)
    assert has_element?(view, "#autopilot-status", "Running")
    refute has_element?(view, "#autopilot-error", "Wait or pause it first")
    refute has_element?(view, "#autopilot-error", "cleanup is unconfirmed")
  end

  for blocker <- [:manual, :paused] do
    test "#{blocker} ownership elsewhere refuses Start without suggesting waiting clears quarantine",
         c do
      other = project("Other project")
      saved = task(other, "Other task")

      case unquote(blocker) do
        :manual ->
          {:ok, {:new, _}} = Runs.admit(other.id, saved.task.id, Ecto.UUID.generate())
          {:ok, _} = Runs.reconcile()

        :paused ->
          {:ok, batch} =
            Engine.admit(other.id, Ecto.UUID.generate(), [saved.task.id], "true", "codex")

          {:ok, _} = Engine.pause(other.id, batch.id, batch.version)
      end

      schemas = [
        Runs.Run,
        Deliveries.Delivery,
        Boss.Deliveries.AutopilotBatch,
        Boss.Deliveries.Request
      ]

      before_start = Enum.map(schemas, &Repo.all/1)
      {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
      settle(view)
      view |> element("#project-autopilot") |> render_click()
      view |> form("#autopilot-form", params()) |> render_submit()
      settle(view)
      assert has_element?(view, "#autopilot-error", "running or paused")
      assert has_element?(view, "#autopilot-error", "cleanup is unconfirmed")
      refute has_element?(view, "#autopilot-error", "Wait or pause it first")
      assert Enum.map(schemas, &Repo.all/1) == before_start
      assert {:ok, nil} = Engine.current(c.project.id)
      refute_receive {:started, _, _}, 30
    end
  end

  test "active single-task delivery shows inline Autopilot blocker and Stop & include unblocks Start",
       c do
    {:ok, _} = Deliveries.start(c.project.id, c.first.task.id, Ecto.UUID.generate(), "true")
    assert_receive {:started, _, active_id}, 1_500

    {:ok, view, _} = live(c.conn, "/projects/#{c.project.id}")
    settle(view)
    view |> element("#project-autopilot") |> render_click()

    assert has_element?(view, "#autopilot-rules-disclosure")
    assert has_element?(view, "#autopilot-active-blocker", "First")
    assert has_element?(view, "#autopilot-stop-active-delivery")
    assert has_element?(view, "#start-autopilot[disabled]")

    view |> element("#autopilot-stop-active-delivery") |> render_click()
    assert_receive {:finished, ^active_id}, 1_500
    settle(view)
    settle(view)

    refute has_element?(view, "#autopilot-active-blocker")
    assert has_element?(view, "#autopilot-selection-count", "2 eligible unfinished tasks")
    refute has_element?(view, "#start-autopilot[disabled]")

    view |> form("#autopilot-form", params()) |> render_submit()
    assert_receive {:started, _, batch_delivery_id}, 1_500
    refute batch_delivery_id == active_id
    settle(view)
    assert has_element?(view, "#autopilot-status", "Running")
  end

  defp project(name) do
    root = Path.join(System.tmp_dir!(), "boss-autopilot-ui-#{Ecto.UUID.generate()}")
    File.mkdir!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    {canonical, 0} = System.cmd("pwd", ["-P"], cd: root)
    root = String.trim(canonical)
    File.mkdir!(Path.join(root, "specs"))

    for args <- [
          ["init", "-q", "-b", "main"],
          ["config", "user.name", "Fixture"],
          ["config", "user.email", "fixture@example.test"],
          ["commit", "-q", "--allow-empty", "-m", "base"],
          ["checkout", "-q", "-b", "user-work"]
        ] do
      assert {_, 0} = System.cmd("git", args, cd: root, stderr_to_stdout: true)
    end

    Repo.insert!(%Projects.Project{
      name: name,
      root_path: root,
      git_common_dir: Path.join(root, ".git"),
      specs_path: Path.join(root, "specs"),
      base_branch: "main"
    })
  end

  defp task(project, name) do
    {:ok, saved} =
      Projects.record_spec(project.id, %{
        relative_path: name <> ".md",
        explicit_id: name,
        title: name,
        original_text: "# " <> name
      })

    saved
  end

  defp params, do: %{"command" => "mix test"}

  defp uncertain_start(c) do
    request = %{
      kind: :start,
      id: Ecto.UUID.generate(),
      tasks: [c.first.task.id, c.second.task.id],
      text: "  mix   test  ",
      parallel: false,
      spec_loop: false,
      reviewer: "claude"
    }

    {:ok, config, hash} = Boss.Checks.Command.parse(request.text)

    batch = %{
      id: Ecto.UUID.generate(),
      project_id: c.project.id,
      command_id: request.id,
      task_ids: request.tasks,
      check_config: config,
      config_hash: hash,
      reviewer: request.reviewer,
      loop_cfg: nil,
      status: "running",
      version: 0,
      reason: nil,
      items: []
    }

    socket = %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        id: "autopilot",
        myself: %Phoenix.LiveComponent.CID{cid: 1},
        project: c.project,
        entries: [],
        supported: true,
        pending: request,
        acting: false,
        command: request.id,
        generation: 3,
        batch: nil,
        open: true,
        load_again: false,
        loading: true,
        loaded: false,
        text: request.text,
        reviewer: request.reviewer,
        error: "The request could not be confirmed. Retry the same saved Autopilot request."
      }
    }

    {socket, request, batch}
  end

  defp hold(owner, delivery, manager) do
    send(owner, {:started, self(), delivery.id})

    receive do
      :stop -> :ok
    after
      10_000 -> :ok
    end

    result = Deliveries.complete(delivery.id, "cancelled")
    send(manager, {:delivery_finished, delivery.id, self(), result})
    send(owner, {:finished, delivery.id})
  end

  defp settle(view) do
    render_async(view, 2_000)
    render(view)
    render_async(view, 2_000)
  end
end
