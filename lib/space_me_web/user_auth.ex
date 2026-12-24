defmodule SpaceMeWeb.UserAuth do
  import Plug.Conn
  import Phoenix.Controller

  alias SpaceMe.Accounts.{Service, User}

  def init(opts), do: opts
  def call(conn, :fetch_current_user), do: fetch_current_user(conn, [])
  def call(conn, :require_user), do: require_user(conn, [])
  def call(conn, :require_admin), do: require_admin(conn, [])

  def fetch_current_user(conn, _opts) do
    case get_session(conn, :user_id) do
      nil ->
        assign_current_user(conn, nil)

      user_id ->
        case Service.get_user(user_id) do
          {:ok, %User{} = user} -> assign_current_user(conn, user)
          _ -> conn |> clear_session() |> assign_current_user(nil)
        end
    end
  end

  def require_user(conn, _opts) do
    if conn.assigns[:current_user] && conn.assigns[:current_actor] do
      conn
    else
      conn
      |> put_flash(:error, "Please log in to continue.")
      |> put_session(:return_to, Phoenix.Controller.current_path(conn))
      |> redirect(to: "/login")
      |> halt()
    end
  end

  def require_admin(conn, _opts) do
    case conn.assigns[:current_user] do
      %User{role: :admin} ->
        conn

      %User{} ->
        conn
        |> put_status(:forbidden)
        |> put_flash(:error, "Administrator access is required.")
        |> redirect(to: "/")
        |> halt()

      _ ->
        conn
        |> put_flash(:error, "Please log in to continue.")
        |> redirect(to: "/login")
        |> halt()
    end
  end

  defp assign_current_user(conn, nil) do
    conn
    |> assign(:current_user, nil)
    |> assign(:current_actor, nil)
  end

  defp assign_current_user(conn, user) do
    conn
    |> assign(:current_user, user)
    |> assign(:current_actor, user.actor)
  end
end
