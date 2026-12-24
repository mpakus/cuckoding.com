defmodule Boss.Repo.Migrations.PinIntakePlanner do
  use Ecto.Migration

  @legacy_no_planner """
  NOT EXISTS (SELECT 1 FROM agent_roles ar JOIN agent_role_members arm ON arm.role_id=ar.id
    WHERE ar.kind='analytic' AND arm.agent_id IN ('claude','cursor','opencode'))
  """

  def up do
    # start_policy is already immutable. Old requests have no planner key.
    execute("""
    CREATE TRIGGER intake_planner_policy BEFORE INSERT ON project_intakes
    WHEN NEW.planning_version=1 AND (
      json_type(NEW.start_policy,'$.planner.version') IS NOT 'integer'
      OR json_extract(NEW.start_policy,'$.planner.version') IS NOT 1
      OR coalesce(json_extract(NEW.start_policy,'$.planner.runner'),'') NOT IN ('codex','claude','cursor','opencode')
      OR (json_extract(NEW.start_policy,'$.planner.runner')!='codex' AND (
        coalesce(json_type(NEW.start_policy,'$.planner.model_id'),'') NOT IN ('text','null')
        OR coalesce(json_type(NEW.start_policy,'$.planner.reasoning_effort'),'') NOT IN ('text','null'))))
    BEGIN SELECT RAISE(ABORT, 'pin the documentation planner at Start'); END
    """)

    execute("""
    CREATE TRIGGER intake_planner_catalog BEFORE UPDATE OF model_catalog ON project_intakes
    WHEN json_extract(NEW.start_policy,'$.planner.version') IS 1
      AND json_extract(NEW.start_policy,'$.planner.runner')!='codex' AND NEW.model_catalog!='{}'
    BEGIN SELECT RAISE(ABORT, 'only a Codex planner can pin a Codex catalog'); END
    """)

    execute("DROP TRIGGER intake_catalog_required")

    catalog_guard("""
    CASE WHEN json_extract(NEW.start_policy,'$.planner.version') IS 1
      THEN json_extract(NEW.start_policy,'$.planner.runner')='codex'
      ELSE #{@legacy_no_planner} END
    """)

    execute("""
    CREATE TRIGGER intake_planner_attempt BEFORE INSERT ON project_intake_attempts
    WHEN EXISTS (SELECT 1 FROM project_intakes r WHERE r.id=NEW.request_id
      AND json_extract(r.start_policy,'$.planner.version') IS 1
      AND json_extract(r.start_policy,'$.planner.runner') IS NOT
        CASE WHEN r.model_catalog!='{}' THEN 'codex' ELSE json_extract(NEW.model_profile,'$.model') END)
    BEGIN SELECT RAISE(ABORT, 'attempt must use the authorized planner'); END
    """)
  end

  def down do
    if repo().query!(
         "SELECT 1 FROM project_intakes WHERE json_extract(start_policy,'$.planner.version') IS 1 LIMIT 1"
       ).rows != [],
       do: raise("Refusing to discard saved documentation planner authorizations")

    execute("DROP TRIGGER intake_planner_catalog")
    execute("DROP TRIGGER intake_planner_attempt")
    execute("DROP TRIGGER intake_planner_policy")
    execute("DROP TRIGGER intake_catalog_required")
    catalog_guard(@legacy_no_planner)
  end

  defp catalog_guard(condition) do
    execute("""
    CREATE TRIGGER intake_catalog_required BEFORE UPDATE OF workspace ON project_intakes
    WHEN NEW.workspace!=OLD.workspace AND NEW.routing_version=2 AND NEW.model_catalog='{}'
      AND (#{condition})
    BEGIN SELECT RAISE(ABORT, 'intake must pin its catalog before workspace effects'); END
    """)
  end
end
