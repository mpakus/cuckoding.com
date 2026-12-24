defmodule Boss.Projects do
  import Ecto.Query
  alias Boss.Projects.{Project, Repository, Spec, SpecRevision}
  alias Boss.Repo
  alias Boss.Tasks.Task

  def list_projects, do: Repo.all(from p in Project, order_by: p.id)
  def get_project!(id), do: Repo.get!(Project, id)
  def change_project(attrs \\ %{}), do: Project.changeset(%Project{}, attrs)

  @doc """
  Records one source observation atomically. Attributes: relative_path,
  original_text, title and optional explicit_id. Returns :created, :unchanged
  or :revised in result.change. A task stays pinned to its initial revision.

  This is persistence only: callers must read/validate files separately. A path
  claiming another identity is rejected; rename reconciliation is not implicit.
  """
  def record_spec(project_id, attrs) do
    spec_changeset = Spec.changeset(project_id, attrs)
    source_changeset = SpecRevision.source_changeset(attrs)

    with {:ok, input} <- Ecto.Changeset.apply_action(spec_changeset, :insert),
         {:ok, source} <- Ecto.Changeset.apply_action(source_changeset, :insert) do
      Repo.transaction(
        fn ->
          project =
            Repo.get(Project, input.project_id) ||
              Repo.rollback(
                Ecto.Changeset.add_error(spec_changeset, :project_id, "does not exist")
              )

          spec = Repo.get_by(Spec, project_id: input.project_id, identity_key: input.identity_key)

          if spec && spec.relative_path != input.relative_path do
            Repo.rollback(
              Ecto.Changeset.add_error(
                spec_changeset,
                :relative_path,
                "ID already belongs to another path"
              )
            )
          end

          spec = spec || insert_record(spec_changeset)

          spec =
            if spec.missing do
              case spec
                   |> Ecto.Changeset.change(missing: false)
                   |> Ecto.Changeset.unique_constraint(:relative_path,
                     name: :specs_project_id_relative_path_index
                   )
                   |> Repo.update() do
                {:ok, present} -> present
                {:error, error} -> Repo.rollback(error)
              end
            else
              spec
            end

          latest = SpecRevision.latest(spec.id)

          observed =
            if project.intake_mode == "specs", do: SpecRevision.file_source(latest), else: latest

          unchanged? =
            observed && observed.content_hash == source.content_hash &&
              observed.original_text == source.original_text &&
              observed.relative_path == spec.relative_path

          revision =
            if unchanged? do
              observed
            else
              source_changeset
              |> Ecto.Changeset.change(
                spec_id: spec.id,
                relative_path: spec.relative_path,
                number: if(latest, do: latest.number + 1, else: 1)
              )
              |> insert_record()
            end

          task =
            Repo.get_by(Task, spec_id: spec.id) ||
              insert_record(Task.changeset(spec, revision, attrs))

          change =
            cond do
              is_nil(latest) -> :created
              unchanged? -> :unchanged
              true -> :revised
            end

          %{spec: spec, revision: revision, task: task, change: change}
        end,
        mode: :immediate
      )
    end
  end

  def list_spec_revisions(spec_id),
    do: Repo.all(from r in SpecRevision, where: r.spec_id == ^spec_id, order_by: r.number)

  def list_spec_entries(project_id) do
    latest =
      from r in SpecRevision,
        group_by: r.spec_id,
        select: %{spec_id: r.spec_id, number: max(r.number)}

    Repo.all(
      from s in Spec,
        join: t in Task,
        on: t.spec_id == s.id,
        join: pin in SpecRevision,
        on: pin.id == t.spec_revision_id,
        join: current in subquery(latest),
        on: current.spec_id == s.id,
        where: s.project_id == ^project_id,
        order_by: s.id,
        select: %{
          id: s.id,
          task_id: t.id,
          title: t.title,
          relative_path: s.relative_path,
          state: t.state,
          state_version: t.state_version,
          attention_reason: t.attention_reason,
          missing: s.missing,
          reference_only:
            type(
              fragment(
                "EXISTS (SELECT 1 FROM project_documentation_sources refs WHERE refs.task_id=?)",
                t.id
              ),
              :boolean
            ),
          latest_revision: current.number,
          task_revision: pin.number
        }
    )
  end

  @doc """
  Returns live per-task execution, role-binding, dependency readiness, and
  spec-rework metadata for the animated Kanban board without altering
  `list_spec_entries/1`'s schema.
  """
  def board_live_meta(project_id) when is_integer(project_id) and project_id > 0 do
    tasks =
      Repo.all(
        from s in Spec,
          join: t in Task,
          on: t.spec_id == s.id,
          join: pin in SpecRevision,
          on: pin.id == t.spec_revision_id,
          where: s.project_id == ^project_id,
          select: %{
            task_id: t.id,
            state: t.state,
            identity_key: s.identity_key,
            relative_path: s.relative_path,
            original_text: pin.original_text
          }
      )

    done_ids =
      tasks
      |> Enum.filter(&(&1.state == "done"))
      |> Enum.flat_map(fn row ->
        case row.identity_key do
          "id:" <> id -> [id]
          _ -> []
        end
      end)
      |> MapSet.new()

    known_ids =
      tasks
      |> Enum.flat_map(fn row ->
        case row.identity_key do
          "id:" <> id -> [id]
          _ -> []
        end
      end)
      |> MapSet.new()

    latest_deliveries =
      Repo.all(
        from d in Boss.Deliveries.Delivery,
          where: d.project_id == ^project_id,
          order_by: [desc: d.inserted_at, desc: d.id],
          select: %{
            id: d.id,
            task_id: d.task_id,
            status: d.status,
            cycle: d.cycle,
            implementer: d.implementer,
            reviewer: d.reviewer,
            analytic: d.analytic
          }
      )
      |> Enum.uniq_by(& &1.task_id)
      |> Map.new(&{&1.task_id, &1})

    impl_bindings =
      if Boss.Projects.RoleBindings.delivery_binding_table_ready?() do
        delivery_ids = Map.values(latest_deliveries) |> Enum.map(& &1.id)

        if delivery_ids == [] do
          %{}
        else
          Repo.all(
            from b in Boss.Deliveries.ImplementerBinding,
              where: b.delivery_id in ^delivery_ids,
              select: {b.delivery_id, b.binding_tag}
          )
          |> Map.new()
        end
      else
        %{}
      end

    rework_counts =
      if Boss.Tasks.Entries.table_ready?() do
        Repo.all(
          from e in Boss.Tasks.Entry,
            where: e.project_id == ^project_id and e.stage == "spec_rework",
            group_by: e.task_id,
            select: {e.task_id, count(e.id)}
        )
        |> Map.new()
      else
        %{}
      end

    Map.new(tasks, fn row ->
      deps =
        case Boss.Projects.SpecDocument.parse(row.relative_path, row.original_text) do
          {:ok, parsed} -> Map.get(parsed, :depends_on) || []
          _ -> []
        end

      unmet = Enum.reject(deps, &MapSet.member?(done_ids, &1))
      missing_deps = Enum.reject(unmet, &MapSet.member?(known_ids, &1))

      del = latest_deliveries[row.task_id]

      impl_tag =
        if del, do: impl_bindings[del.id] || short_runner_tag("Implementer", del.implementer)

      rev_tag = if del, do: short_runner_tag("Reviewer", del.reviewer)
      ana_tag = if del, do: short_runner_tag("Analytic", del.analytic)

      {row.task_id,
       %{
         delivery_status: del && del.status,
         cycle: (del && del.cycle) || 0,
         implementer_tag: impl_tag,
         reviewer_tag: rev_tag,
         analytic_tag: ana_tag,
         rework_count: Map.get(rework_counts, row.task_id, 0),
         deps: deps,
         dep_ready?: unmet == [] and missing_deps == [],
         waiting_on: Enum.take(unmet, 2)
       }}
    end)
  rescue
    _ -> %{}
  end

  def board_live_meta(_), do: %{}

  defp short_runner_tag(prefix, nil), do: prefix

  defp short_runner_tag(prefix, runner) do
    "#{prefix}:#{Boss.Agents.Roles.agent_label(runner)}"
  end

  defp insert_record(changeset) do
    case Repo.insert(changeset) do
      {:ok, record} -> record
      {:error, error} -> Repo.rollback(error)
    end
  end

  def create_project(attrs) do
    changeset = change_project(attrs)

    if changeset.valid? do
      project = Ecto.Changeset.apply_changes(changeset)

      case Repository.inspect(project.root_path, project.specs_path, project.base_branch) do
        {:ok, paths} ->
          changeset =
            changeset
            |> Ecto.Changeset.change(
              Map.take(paths, [:root_path, :git_common_dir, :specs_path, :base_branch])
            )
            |> Ecto.Changeset.put_change(:name, project.name || Path.basename(paths.root_path))
            |> Ecto.Changeset.validate_length(:name, max: 120, count: :graphemes)

          if project.intake_mode == "documentation" and is_nil(project.base_branch),
            do: register_managed(changeset, paths),
            else: Repo.insert(changeset)

        {:error, reason} ->
          changeset
          |> Ecto.Changeset.add_error(:root_path, error_message(reason))
          |> Ecto.Changeset.apply_action(:insert)
      end
    else
      Ecto.Changeset.apply_action(changeset, :insert)
    end
  end

  defp register_managed(changeset, paths) do
    branch = "boss/autopilot/" <> Ecto.UUID.generate()

    Repo.transaction(
      fn ->
        case Repo.insert(Ecto.Changeset.put_change(changeset, :base_branch, branch)) do
          {:ok, project} ->
            case Repository.managed_target(paths, branch) do
              :ok ->
                project

              {:error, reason} ->
                Repo.rollback(
                  Ecto.Changeset.add_error(changeset, :root_path, error_message(reason))
                )
            end

          {:error, changeset} ->
            Repo.rollback(changeset)
        end
      end,
      mode: :immediate
    )
  end

  defp error_message(:managed_target_failed), do: "could not create the local Autopilot branch"

  defp error_message(:invalid_base_branch),
    do: "must have a local base branch with at least one commit"

  defp error_message(:specs_missing), do: "must contain an existing specs directory"
  defp error_message(:specs_symlink), do: "specs directory must not contain symlinks"
  defp error_message(:specs_outside_project), do: "specs directory must be inside the project"
  defp error_message(:invalid_specs_directory), do: "specs path must be a directory"
  defp error_message(_), do: "must be an accessible Git working tree"
end
