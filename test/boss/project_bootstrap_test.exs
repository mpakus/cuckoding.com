defmodule Boss.Projects.BootstrapTest do
  use Boss.DataCase, async: false
  alias Boss.Projects
  alias Boss.Projects.Bootstrap

  @moduletag skip: :os.type() != {:unix, :darwin}

  setup do
    root = Path.join(System.tmp_dir!(), "boss-bootstrap-#{Ecto.UUID.generate()}")
    File.mkdir!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    {physical, 0} = System.cmd("/bin/pwd", ["-P"], cd: root)
    root = String.trim_trailing(physical, "\n")
    path = Path.join(root, "My project")
    File.mkdir!(path)
    %{root: root, path: path}
  end

  test "commits exactly the brief on main and registers a separate target without starting intake",
       %{path: path} do
    brief = "# Привет\r\n\r\n- Preserve trailing spaces  \r\n\n"
    assert {:ok, project} = Bootstrap.create(path, brief)
    assert Projects.get_project!(project.id) == project
    assert project.root_path == path
    assert project.name == "My project"
    assert project.specs_path == Path.join(path, "docs")
    assert project.intake_mode == "documentation"
    assert "boss/autopilot/" <> _ = project.base_branch
    assert git(path, ["branch", "--show-current"]) == "main\n"
    assert git(path, ["log", "-1", "--format=%an <%ae>"]) == "BOSS <boss@localhost>\n"
    assert git(path, ["rev-list", "--count", "HEAD"]) == "1\n"
    assert git(path, ["rev-parse", "HEAD"]) == git(path, ["rev-parse", project.base_branch])
    assert git(path, ["ls-tree", "-r", "--name-only", "HEAD"]) == "docs/product.md\n"
    assert git(path, ["show", "HEAD:docs/product.md"]) == brief
    assert File.read!(Path.join(path, "docs/product.md")) == brief
    assert git(path, ["status", "--porcelain"]) == ""
    assert git(path, ["remote"]) == ""
    assert Projects.Intake.latest(project.id) == nil
    assert Projects.list_spec_entries(project.id) == []
  end

  test "rejects invalid Markdown before touching the folder and accepts exactly 64 KiB", %{
    path: path
  } do
    max = String.duplicate("é", 32_768)

    for brief <- [nil, [], "", " \t\n", <<255>>, "a\0b", max <> "x"] do
      assert {:error, :invalid_brief} = Bootstrap.create(path, brief)
      assert File.ls!(path) == []
    end

    assert {:ok, _} = Bootstrap.create(path, max)
    assert git(path, ["show", "HEAD:docs/product.md"]) == max
  end

  test "rejects invalid folders and symlink components", %{path: path, root: root} do
    link = Path.join(root, "link")
    File.ln_s!(path, link)
    child = Path.join(path, "child")
    File.mkdir!(child)
    file = Path.join(root, "file")
    File.write!(file, "original")

    for dir <- [
          nil,
          "",
          "child",
          file,
          link,
          Path.join(link, "child"),
          Path.join(root, "missing")
        ] do
      assert {:error, :invalid_directory} = Bootstrap.create(dir, "# Brief")
    end

    assert File.ls!(child) == []
    assert File.read!(file) == "original"
  end

  test "never replaces hidden files or initializes a child of another repository",
       %{path: path, root: root} do
    File.write!(Path.join(path, ".hidden"), "existing")
    assert {:error, :directory_not_empty} = Bootstrap.create(path, "# Brief")
    assert File.ls!(path) == [".hidden"]
    assert File.read!(Path.join(path, ".hidden")) == "existing"

    git(root, ["init", "-b", "owner"])
    child = Path.join(root, "empty")
    File.mkdir!(child)
    assert {:error, :inside_repository} = Bootstrap.create(child, "# Brief")
    assert File.ls!(child) == []
    assert git(root, ["symbolic-ref", "HEAD"]) == "refs/heads/owner\n"
    assert Projects.list_projects() == []
  end

  test "rejects a broken parent gitfile and a bare repository", %{path: path, root: root} do
    File.write!(Path.join(root, ".git"), "gitdir: missing")
    assert {:error, :inside_repository} = Bootstrap.create(path, "# Brief")
    assert File.ls!(path) == []
    assert File.read!(Path.join(root, ".git")) == "gitdir: missing"

    File.rm!(Path.join(root, ".git"))
    git(root, ["init", "--bare", "-b", "owner"])
    assert {:error, :inside_repository} = Bootstrap.create(path, "# Brief")
    assert File.ls!(path) == []
  end

  test "isolates inherited Git paths and templates", %{root: root, path: path} do
    template = Path.join(root, "template")
    File.mkdir!(template)
    File.write!(Path.join(template, "marker"), "untrusted")
    index = Path.join(root, "other-index")
    File.write!(index, "unrelated")

    for {key, value} <- [{"GIT_INDEX_FILE", index}, {"GIT_TEMPLATE_DIR", template}] do
      old = System.get_env(key)
      on_exit(fn -> if old, do: System.put_env(key, old), else: System.delete_env(key) end)
      System.put_env(key, value)
    end

    assert {:ok, _} = Bootstrap.create(path, "# Brief")
    refute File.exists?(Path.join(path, ".git/marker"))
    assert File.read!(index) == "unrelated"
    assert System.get_env("GIT_INDEX_FILE") == index
  end

  test "a failed registration retains the new files without touching the original repository",
       %{path: path, root: root} do
    assert {:ok, original} = Bootstrap.create(path, "# Original")
    backup = Path.join(root, "moved")
    File.rename!(path, backup)
    File.mkdir!(path)
    assert {:error, :registration_failed} = Bootstrap.create(path, "# Second")
    assert git(path, ["show", "HEAD:docs/product.md"]) == "# Second"
    assert git(backup, ["show", "HEAD:docs/product.md"]) == "# Original"
    assert Projects.list_projects() == [original]
  end

  defp git(path, args) do
    {output, 0} = System.cmd("git", ["-C", path | args])
    output
  end
end
