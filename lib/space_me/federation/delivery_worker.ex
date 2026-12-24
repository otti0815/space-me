defmodule SpaceMe.Federation.DeliveryWorker do
  use Oban.Worker, queue: :federation, max_attempts: 8

  alias SpaceMe.Federation.{Actor, HttpSignatures, SafeHTTP}
  alias SpaceMe.Moderation.Service, as: Moderation

  @impl true
  def perform(%Oban.Job{
        args: %{"actor_id" => actor_id, "inbox" => inbox, "activity" => activity}
      }) do
    if Moderation.domain_blocked?(URI.parse(inbox).host) do
      :ok
    else
      actor = Ash.get!(Actor, actor_id)
      body = Jason.encode!(activity)
      headers = HttpSignatures.sign_request(actor, :post, inbox, body)

      case SafeHTTP.post_json(inbox, body, headers) do
        {:ok, _response} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end
  end
end
