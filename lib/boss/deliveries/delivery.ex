defmodule Boss.Deliveries.Delivery do
  use Ecto.Schema
  @primary_key {:id, :string, autogenerate: false}
  schema "deliveries" do
    belongs_to :project, Boss.Projects.Project
    belongs_to :task, Boss.Tasks.Task
    belongs_to :spec_revision, Boss.Projects.SpecRevision
    field :command_id, :string
    field :retry_review_id, :string
    field :retry_implementation_id, :string
    field :execution_recovery_version, :integer, default: 0
    field :checkpoint_recovery_version, :integer, default: 0
    field :provider_recovery_version, :integer, default: 0
    field :retry_source_check_id, :string
    field :implementation_network_version, :integer, default: 0
    field :retry_candidate_commit, :string
    field :reviewer, :string, default: "codex"
    field :implementer, :string, default: "codex"
    field :analytic, :string, default: "codex"
    field :autonomy_version, :integer, default: 0
    field :routing_version, :integer, default: 1
    field :peer_review_version, :integer, load_in_query: false, writable: :insert
    field :implementer_policy_version, :integer, load_in_query: false, writable: :insert
    field :model_catalog, :map, default: %{}
    field :failure_code, :string
    field :admitted_version, :integer
    field :task_version, :integer
    field :check_config, :map
    field :config_hash, :string
    field :status, :string, default: "planning"
    field :cycle, :integer, default: 0
    field :cleanup, :string, default: "pending"
    field :intent, :map, default: %{}
    field :integration_intent, :map, default: %{}
    field :integration_command_id, :string
    field :reason, :string
    has_many :steps, Boss.Deliveries.Step
    timestamps(type: :utc_datetime_usec)
  end
end
