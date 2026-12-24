defmodule SpaceMe.RateLimit do
  use GenServer

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  def allowed?(key, limit, window_ms) do
    GenServer.call(__MODULE__, {:check, key, limit, window_ms})
  end

  @impl true
  def init(_opts) do
    table = :ets.new(__MODULE__, [:named_table, :private])
    schedule_cleanup()
    {:ok, %{table: table}}
  end

  @impl true
  def handle_call({:check, key, limit, window_ms}, _from, state) do
    now = System.system_time(:millisecond)
    window = div(now, window_ms)
    table_key = {key, window}
    expires_at = now + window_ms

    count =
      case :ets.lookup(state.table, table_key) do
        [{^table_key, existing, expiry}] when now < expiry ->
          :ets.update_counter(state.table, table_key, {2, 1})
          existing + 1

        _ ->
          :ets.insert(state.table, {table_key, 1, expires_at})
          1
      end

    {:reply, count <= limit, state}
  end

  @impl true
  def handle_info(:cleanup, state) do
    now = System.system_time(:millisecond)

    state.table
    |> :ets.tab2list()
    |> Enum.each(fn {key, _count, expiry} ->
      if expiry <= now, do: :ets.delete(state.table, key)
    end)

    schedule_cleanup()
    {:noreply, state}
  end

  defp schedule_cleanup do
    Process.send_after(self(), :cleanup, 60_000)
  end
end
