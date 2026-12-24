defmodule SpaceMeWeb.HealthController do
  use SpaceMeWeb, :controller

  def show(conn, _params) do
    case Ecto.Adapters.SQL.query(SpaceMe.Repo, "SELECT 1", []) do
      {:ok, _} -> json(conn, %{status: "ok"})
      {:error, _} -> conn |> put_status(503) |> json(%{status: "unavailable"})
    end
  end
end
