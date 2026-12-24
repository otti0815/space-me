defmodule SpaceMe.Federation.InboxWorker do
  use Oban.Worker, queue: :federation, max_attempts: 5

  alias SpaceMe.Federation.{Inbox, InboxMessage}

  @impl true
  def perform(%Oban.Job{args: %{"activity" => activity}}) do
    activity_uri = activity["id"] || derived_uri(activity)

    case InboxMessage
         |> Ash.Query.for_read(:by_activity_uri, %{activity_uri: activity_uri})
         |> Ash.read_one() do
      {:ok, %InboxMessage{processed_at: nil} = message} -> process_and_mark(message, activity)
      {:ok, %InboxMessage{}} -> :ok
      {:ok, nil} -> insert_and_process(activity_uri, activity)
      {:error, error} -> {:error, error}
    end
  end

  defp insert_and_process(activity_uri, activity) do
    case Ash.create(
           InboxMessage,
           %{activity_uri: activity_uri, payload: activity, processed_at: nil},
           action: :create
         ) do
      {:ok, message} -> process_and_mark(message, activity)
      {:error, _} -> :ok
    end
  end

  defp process_and_mark(message, activity) do
    case Inbox.process(activity) do
      :ok ->
        case Ash.update(
               message,
               %{processed_at: DateTime.utc_now() |> DateTime.truncate(:second)},
               action: :update
             ) do
          {:ok, _} -> :ok
          {:error, error} -> {:error, error}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp derived_uri(activity) do
    digest =
      activity
      |> Jason.encode!()
      |> then(&:crypto.hash(:sha256, &1))
      |> Base.encode16(case: :lower)

    "urn:sha256:" <> digest
  end
end
