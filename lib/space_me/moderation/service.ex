defmodule SpaceMe.Moderation.Service do
  import Ash.Expr
  require Ash.Query

  alias SpaceMe.Moderation.{Block, DomainBlock, Mute, Report}
  alias SpaceMe.Social.Follow

  def hidden?(nil, _target_id), do: false
  def hidden?(actor, target_id), do: blocked?(actor, target_id) or muted?(actor, target_id)

  def blocked?(nil, _target_id), do: false

  def blocked?(actor, target_id) do
    Block
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(
      expr(
        (owner_id == ^actor.id and target_id == ^target_id) or
          (owner_id == ^target_id and target_id == ^actor.id)
      )
    )
    |> Ash.exists?()
  end

  def muted?(nil, _target_id), do: false

  def muted?(actor, target_id) do
    Mute
    |> Ash.Query.for_read(:between, %{owner_id: actor.id, target_id: target_id})
    |> Ash.exists?()
  end

  def block(actor, target) do
    with {:ok, _} <-
           Ash.create(Block, %{owner_id: actor.id, target_id: target.id}, action: :create) do
      remove_follow_relationships(actor.id, target.id)
    end
  end

  def unblock(actor, target) do
    destroy_between(Block, actor.id, target.id)
  end

  def mute(actor, target) do
    Ash.create(Mute, %{owner_id: actor.id, target_id: target.id}, action: :create)
  end

  def unmute(actor, target) do
    destroy_between(Mute, actor.id, target.id)
  end

  def report(actor, reported, post, params) do
    Report
    |> Ash.create(
      %{
        reporter_id: actor.id,
        reported_id: reported.id,
        post_id: post && post.id,
        reason: Map.get(params, "reason", "Other"),
        details: Map.get(params, "details", "")
      },
      action: :create
    )
  end

  def list_reports do
    Report
    |> Ash.Query.for_read(:read)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(100)
    |> Ash.read!(load: [:reporter, :reported, :post])
  end

  def set_report_status(report, status) when status in ["open", "resolved", "dismissed"] do
    Ash.update(report, %{status: String.to_atom(status)}, action: :update)
  end

  def set_report_status(_, _), do: {:error, "Invalid report status."}

  def add_domain_block(params) do
    domain = params |> Map.get("domain", "") |> String.trim() |> String.downcase()

    DomainBlock
    |> Ash.create(
      %{domain: domain, reason: Map.get(params, "reason", "")},
      action: :create
    )
  end

  def remove_domain_block(id) do
    with {:ok, %DomainBlock{} = block} <- Ash.get(DomainBlock, id), do: Ash.destroy(block)
  end

  def domain_blocked?(domain) do
    case DomainBlock |> Ash.Query.for_read(:by_domain, %{domain: domain}) |> Ash.read_one() do
      {:ok, %DomainBlock{}} -> true
      _ -> false
    end
  end

  def list_domain_blocks do
    DomainBlock
    |> Ash.Query.for_read(:read)
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.read!()
  end

  defp destroy_between(resource, owner_id, target_id) do
    case resource
         |> Ash.Query.for_read(:between, %{owner_id: owner_id, target_id: target_id})
         |> Ash.read_one() do
      {:ok, nil} -> {:ok, nil}
      {:ok, record} -> Ash.destroy(record)
      {:error, error} -> {:error, error}
    end
  end

  defp remove_follow_relationships(left_id, right_id) do
    Follow
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(
      expr(
        (follower_id == ^left_id and followed_id == ^right_id) or
          (follower_id == ^right_id and followed_id == ^left_id)
      )
    )
    |> Ash.read!()
    |> Enum.each(&Ash.destroy!/1)

    :ok
  end
end
