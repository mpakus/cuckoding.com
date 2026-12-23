defmodule BossWeb.CreateProjectLiveTest do
  use BossWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  alias Boss.Projects

  @brief "# Greeting CLI\n\n- Print hello, Ada.\n- Accept <name> & spaces.\n"

  setup %{conn: conn} do
    scratch = Path.join(System.tmp_dir!(), "boss-new-#{Ecto.UUID.generate()}")
    File.mkdir!(scratch)
    on_exit(fn -> File.rm_rf!(scratch) end)
    {path, 0} = System.cmd("/bin/pwd", ["-P"], cd: scratch)

    previous = Application.fetch_env(:boss, :folder_picker_server)
    Application.put_env(:boss, :folder_picker_server, self())

    on_exit(fn ->
      case previous do
        {:ok, server} -> Application.put_env(:boss, :folder_picker_server, server)
        :error -> Application.delete_env(:boss, :folder_picker_server)
      end
    end)

    conn = %{conn | host: "127.0.0.1", port: 4002}
    {:ok, view, _} = live(conn, "/")
    view |> element("#new-project") |> render_click()
    %{conn: conn, view: view, root: String.trim_trailing(path)}
  end

  test "commits the brief only in the chosen folder and opens an idle documentation project", c do
    assert has_element?(c.view, "#create-project[disabled]")
    assert has_element?(c.view, "#new_project_directory[readonly]")
    assert has_element?(c.view, "#create-project-form", "docs/product.md")
    refute has_element?(c.view, "#create-project-form input[name='new_project[directory]']")
    choose(c.view, {:ok, c.root})
    assert has_element?(c.view, "#create-project", Path.basename(c.root))
    assert File.ls!(c.root) == []
    assert Projects.list_projects() == []

    response =
      c.view
      |> form("#create-project-form", new_project: %{brief: @brief})
      |> render_submit(%{"new_project" => %{"directory" => "/forged"}})

    assert [project] = Projects.list_projects()
    assert project.root_path == c.root
    assert project.intake_mode == "documentation"
    assert File.read!(Path.join(c.root, "docs/product.md")) == @brief
    {:ok, workspace, _} = follow_redirect(response, c.conn)
    render_async(workspace, 2_000)
    assert has_element?(workspace, "#start-autopilot")
    assert Projects.Intake.latest(project.id) == nil
    assert Projects.list_spec_entries(project.id) == []
  end

  test "cancel, picker failure and failed validation retain the draft and chosen folder", c do
    c.view |> form("#create-project-form", new_project: %{brief: @brief}) |> render_change()
    assert has_element?(c.view, "#create-project-form", "#{byte_size(@brief)} / 65,536 bytes")
    choose(c.view, :cancelled)
    assert has_element?(c.view, "#create-project[disabled]")
    choose(c.view, {:ok, c.root})

    for result <- [:cancelled, {:error, :unavailable}] do
      choose(c.view, result)
      assert has_element?(c.view, "#new_project_directory[value='#{c.root}']")
      assert has_element?(c.view, "#new_project_brief", "Print hello, Ada.")
    end

    assert render(c.view) =~ "Folder selection is unavailable"
    c.view |> element("#connect-repository") |> render_click()
    assert has_element?(c.view, "#add-project[disabled]")
    c.view |> element("#new-project") |> render_click()
    assert has_element?(c.view, "#new_project_brief", "Print hello, Ada.")
    File.write!(Path.join(c.root, "keep"), "existing")
    c.view |> form("#create-project-form") |> render_submit()
    assert has_element?(c.view, "#create-project-form [role=alert]", "empty folder")
    assert has_element?(c.view, "#new_project_brief", "Print hello, Ada.")
    assert File.ls!(c.root) == ["keep"]
    assert Projects.list_projects() == []
  end

  test "invalid Markdown input cannot create a project", c do
    choose(c.view, {:ok, c.root})
    c.view |> form("#create-project-form", new_project: %{brief: "  \n"}) |> render_submit()
    assert has_element?(c.view, "#create-project-form [role=alert]", "Markdown brief")
    assert File.ls!(c.root) == []
    assert Projects.list_projects() == []
  end

  test "a stale or forged submission cannot initialize a different folder", c do
    forged = %{"new_project" => %{"brief" => @brief, "directory" => c.root}}
    render_submit(c.view, "create_project", forged)
    assert File.ls!(c.root) == []
    first = Path.join(c.root, "first")
    other = Path.join(c.root, "other")
    File.mkdir!(first)
    File.mkdir!(other)
    choose(c.view, {:ok, first})
    stale = submission(c.view)
    c.view |> element("#choose-new-project") |> render_click()
    assert_receive {:"$gen_call", from, {:choose, :new_project, ^first}}, 2_000
    assert has_element?(c.view, "#create-project[disabled]")
    render_submit(c.view, "create_project", stale)
    assert File.ls!(first) == []
    GenServer.reply(from, {:ok, other})
    render_async(c.view, 2_000)
    render_submit(c.view, "create_project", stale)
    assert File.ls!(other) == []
    fresh = submission(c.view)
    refute stale == fresh
    c.view |> element("#connect-repository") |> render_click()
    assert has_element?(c.view, "#add-project[disabled]")
    render_submit(c.view, "create_project", fresh)
    assert File.ls!(other) == []
    assert Projects.list_projects() == []
  end

  defp submission(view) do
    [id] =
      view
      |> element("input[name='new_project[selection_id]']")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.attribute("value")

    %{"new_project" => %{"brief" => @brief, "selection_id" => id}}
  end

  defp choose(view, result) do
    view |> element("#choose-new-project") |> render_click()
    assert_receive {:"$gen_call", from, {:choose, :new_project, _}}, 2_000
    GenServer.reply(from, result)
    render_async(view, 2_000)
  end
end
