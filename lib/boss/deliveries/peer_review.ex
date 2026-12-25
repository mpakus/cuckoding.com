defmodule Boss.Deliveries.PeerReview do
  @moduledoc false
  import Ecto.Query
  alias Boss.Repo

  # Inherit each policy from the original authorization. Historical schemas
  # may predate one or both insert-only columns.
  def insert!(record, source \\ :new)

  def insert!(%{routing_version: 2} = record, source) do
    pinned =
      Enum.reduce([:peer_review_version, :implementer_policy_version], record, fn field, acc ->
        if installed?(field), do: Map.put(acc, field, version(source, field)), else: acc
      end)

    %{Repo.insert!(pinned) | peer_review_version: nil, implementer_policy_version: nil}
  end

  def insert!(record, _source), do: Repo.insert!(record)

  def excluded_authors(
        %{reviewer: "codex", implementer: "codex", routing_version: 2} = d,
        kind,
        cycle,
        steps
      )
      when kind in ["review", "merge_review"] do
    if installed?(:peer_review_version) and version(d, :peer_review_version) == 1 do
      case Enum.find(
             steps,
             &(&1.kind == "implement" and &1.status == "finished" and &1.cycle == cycle)
           ) do
        %{input: %{"model_profile" => %{"model" => model}}} when is_binary(model) ->
          {:ok, [model]}

        _ ->
          {:error, :missing_evidence}
      end
    else
      {:ok, []}
    end
  end

  def excluded_authors(_, _, _, _), do: {:ok, []}

  def bound_implementer?(delivery) do
    installed?(:implementer_policy_version) and
      version(delivery, :implementer_policy_version) == 1
  end

  defp version(:new, _), do: 1
  defp version(%schema{id: id}, field), do: version({schema, id}, field)

  defp version({schema, id}, field) do
    Repo.one!(from r in schema, where: r.id == ^id, select: field(r, ^field))
  end

  defp installed?(field) do
    Repo.query!("SELECT 1 FROM pragma_table_info('deliveries') WHERE name=?", [
      Atom.to_string(field)
    ]).rows ==
      [[1]]
  end
end
