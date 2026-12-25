defmodule Boss.Repo.Migrations.PinImplementerPolicy do
  use Ecto.Migration

  @tables ~w(project_intakes autopilots delivery_requests deliveries)

  def up do
    for table <- @tables do
      execute("""
      ALTER TABLE #{table} ADD COLUMN implementer_policy_version INTEGER NOT NULL DEFAULT 0
        CHECK (implementer_policy_version=0 OR (implementer_policy_version=1 AND routing_version=2))
      """)

      execute("""
      CREATE TRIGGER #{table}_implementer_policy BEFORE UPDATE OF implementer_policy_version ON #{table}
      WHEN NEW.implementer_policy_version IS NOT OLD.implementer_policy_version
      BEGIN SELECT RAISE(ABORT, 'implementer policy is immutable'); END
      """)
    end

    guard("intake_batch", "INSERT ON autopilots", """
    EXISTS (SELECT 1 FROM project_intakes i WHERE i.project_id=NEW.project_id
      AND i.command_id=NEW.command_id AND i.implementer_policy_version!=NEW.implementer_policy_version)
    """)

    guard("batch_item", "INSERT ON autopilot_items", """
    EXISTS (SELECT 1 FROM autopilots b JOIN delivery_requests r ON r.id=NEW.request_id
      WHERE b.id=NEW.autopilot_id AND b.implementer_policy_version!=r.implementer_policy_version)
    """)

    for {name, event} <- [
          {"loop_pass", "INSERT"},
          {"loop_link", "UPDATE OF autopilot_id, parent_autopilot_id, next_autopilot_id"}
        ] do
      guard(name, event <> " ON autopilot_loop_configs", """
      EXISTS (SELECT 1 FROM autopilots b JOIN autopilots relative
        ON relative.id IN (NEW.parent_autopilot_id, NEW.next_autopilot_id)
        WHERE b.id=NEW.autopilot_id AND b.peer_review_version=relative.peer_review_version
          AND b.implementer_policy_version!=relative.implementer_policy_version)
      """)
    end

    guard("delivery_source", "INSERT ON deliveries", """
    EXISTS (SELECT 1 FROM delivery_requests r WHERE r.task_id=NEW.task_id
      AND r.command_id=NEW.command_id AND r.implementer_policy_version!=NEW.implementer_policy_version)
    OR EXISTS (SELECT 1 FROM delivery_steps source JOIN deliveries parent ON parent.id=source.delivery_id
      WHERE source.id=coalesce(NEW.retry_source_check_id, NEW.retry_implementation_id, NEW.retry_review_id)
        AND parent.implementer_policy_version!=NEW.implementer_policy_version)
    """)

    for action <- ~w(UPDATE DELETE) do
      execute("""
      CREATE TRIGGER assigned_implementer_#{action} BEFORE #{action} ON delivery_implementer_bindings
      BEGIN SELECT RAISE(ABORT, 'assigned implementer is immutable'); END
      """)
    end

    execute("""
    CREATE TRIGGER assigned_implementer_insert BEFORE INSERT ON delivery_implementer_bindings
    WHEN EXISTS (SELECT 1 FROM delivery_implementer_bindings WHERE delivery_id=NEW.delivery_id)
      OR NOT EXISTS (SELECT 1 FROM deliveries d
        WHERE d.id=NEW.delivery_id AND d.project_id=NEW.project_id AND d.task_id=NEW.task_id
          AND d.implementer=NEW.agent_id AND d.status='planning'
          AND (d.implementer_policy_version=0 OR d.implementer!='codex' OR NEW.model_id IS NULL
            OR d.model_catalog='{}' OR (
              json_extract(d.model_catalog,'$.primary.model')=NEW.model_id
              AND (NEW.reasoning_effort IS NULL OR
                json_extract(d.model_catalog,'$.primary.reasoning_effort')=NEW.reasoning_effort)
              AND json_type(d.model_catalog,'$.small')='null')))
    BEGIN SELECT RAISE(ABORT, 'binding must match the admitted delivery'); END
    """)

    execute("""
    CREATE TRIGGER implementer_catalog BEFORE UPDATE OF model_catalog ON deliveries
    WHEN NEW.implementer_policy_version=1 AND NEW.implementer='codex' AND EXISTS (
      SELECT 1 FROM delivery_implementer_bindings b WHERE b.delivery_id=NEW.id AND b.model_id IS NOT NULL
        AND (json_extract(NEW.model_catalog,'$.primary.model') IS NOT b.model_id
          OR (b.reasoning_effort IS NOT NULL AND
              json_extract(NEW.model_catalog,'$.primary.reasoning_effort') IS NOT b.reasoning_effort)
          OR json_type(NEW.model_catalog,'$.small') IS NOT 'null'))
    BEGIN SELECT RAISE(ABORT, 'catalog must honor the assigned implementer'); END
    """)
  end

  def down do
    for table <- @tables do
      if repo().query!("SELECT 1 FROM #{table} WHERE implementer_policy_version=1 LIMIT 1").rows !=
           [],
         do: raise("Refusing to discard the saved implementer policy")
    end

    execute("DROP TRIGGER implementer_catalog")

    for action <- ~w(INSERT UPDATE DELETE),
        do: execute("DROP TRIGGER assigned_implementer_#{action}")

    for name <- ~w(delivery_source loop_link loop_pass batch_item intake_batch),
        do: execute("DROP TRIGGER implementer_policy_#{name}")

    for table <- @tables do
      execute("DROP TRIGGER #{table}_implementer_policy")
      execute("ALTER TABLE #{table} DROP COLUMN implementer_policy_version")
    end
  end

  defp guard(name, event, mismatch) do
    execute("""
    CREATE TRIGGER implementer_policy_#{name} BEFORE #{event}
    WHEN #{mismatch}
    BEGIN SELECT RAISE(ABORT, 'child must inherit implementer policy'); END
    """)
  end
end
