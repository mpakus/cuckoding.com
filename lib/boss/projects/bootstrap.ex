defmodule Boss.Projects.Bootstrap do
  @moduledoc """
  Initializes a local documentation project in an empty, native-selected folder.
  Setup and registration failures leave the folder intact for inspection.
  """

  alias Boss.Agents.Workspace
  alias Boss.Projects

  @source "docs/product.md"
  @max_directory_bytes 4096 - byte_size("/" <> @source)

  def create(directory, brief) do
    with :ok <- validate_brief(brief),
         :ok <- validate_directory(directory),
         :ok <- outside_repository(directory),
         :ok <- initialize(directory, brief) do
      register(directory)
    end
  end

  defp validate_brief(brief) do
    if is_binary(brief) and byte_size(brief) in 1..65_536 and String.valid?(brief) and
         not String.contains?(brief, <<0>>) and String.trim(brief) != "",
       do: :ok,
       else: {:error, :invalid_brief}
  end

  defp validate_directory(directory) do
    with true <-
           is_binary(directory) and byte_size(directory) in 1..@max_directory_bytes and
             String.valid?(directory),
         false <- String.contains?(directory, [<<0>>, "\r", "\n"]),
         true <- Path.type(directory) == :absolute and Path.expand(directory) == directory,
         true <- String.length(Path.basename(directory)) <= 120,
         :ok <- check_components(Path.split(directory)),
         {:ok, []} <- File.ls(directory) do
      :ok
    else
      {:ok, [_ | _]} -> {:error, :directory_not_empty}
      {:error, :inside_repository} = error -> error
      _ -> {:error, :invalid_directory}
    end
  end

  # Reject even broken .git files and symlinks that Git discovery might ignore.
  defp check_components([_]), do: :ok

  defp check_components([parent, part | rest]) do
    path = Path.join(parent, part)

    case {File.lstat(path), File.lstat(Path.join(parent, ".git"))} do
      {{:ok, %{type: :directory}}, {:error, :enoent}} -> check_components([path | rest])
      {_, {:ok, _}} -> {:error, :inside_repository}
      _ -> {:error, :invalid_directory}
    end
  end

  defp outside_repository(directory) do
    case git(directory, ["rev-parse", "--git-dir"]) do
      {:error, {:git_exit, 128}} -> :ok
      {:ok, _} -> {:error, :inside_repository}
      _ -> {:error, :setup_failed}
    end
  end

  defp initialize(directory, brief) do
    path = Path.join(directory, @source)

    with :ok <- File.mkdir(Path.join(directory, ".git")),
         {:ok, [".git"]} <- File.ls(directory),
         {:ok, _} <- git(directory, ["init", "--template=", "-b", "main"]),
         :ok <- File.mkdir(Path.join(directory, "docs")),
         :ok <- File.write(path, brief, [:exclusive]),
         {:ok, _} <- git(directory, ["add", "--", @source]),
         {:ok, _} <-
           git(directory, [
             "-c",
             "user.name=BOSS",
             "-c",
             "user.email=boss@localhost",
             "commit",
             "-m",
             "Add project brief",
             "--",
             @source
           ]),
         {:ok, "refs/heads/main"} <- git(directory, ["symbolic-ref", "HEAD"]),
         {:ok, ^brief} <- File.read(path),
         {:ok, hash} <- git(directory, ["hash-object", "--no-filters", "--", @source]),
         {:ok, tree} <- git(directory, ["ls-tree", "-rz", "HEAD"]),
         true <- tree == "100644 blob #{hash}\t#{@source}\0",
         {:ok, ""} <- git(directory, ["status", "--porcelain", "-z", "--ignored"]) do
      :ok
    else
      _ -> {:error, :setup_failed}
    end
  end

  defp git(directory, args) do
    Workspace.git(
      directory,
      ["-c", "core.attributesFile=/dev/null", "-c", "core.excludesFile=/dev/null" | args],
      timeout_ms: 2_000,
      git_env: [{"GIT_ATTR_NOSYSTEM", "1"}]
    )
  end

  defp register(directory) do
    case Projects.create_project(%{
           root_path: directory,
           specs_path: "docs",
           intake_mode: "documentation"
         }) do
      {:ok, _} = result -> result
      {:error, _} -> {:error, :registration_failed}
    end
  rescue
    _ in [DBConnection.ConnectionError, Exqlite.Error] -> {:error, :registration_failed}
  end
end
