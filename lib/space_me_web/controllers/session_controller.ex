defmodule SpaceMeWeb.SessionController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Accounts.Service, as: Accounts
  alias SpaceMe.RateLimit
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def new_registration(conn, _params) do
    render(conn, :register,
      page_title: "Create your space",
      registration_mode: Accounts.registration_mode(),
      form: %{}
    )
  end

  def create_registration(conn, params) do
    if RateLimit.allowed?("register:" <> Helpers.remote_ip(conn), 5, 60_000) do
      case Accounts.register(params) do
        {:ok, %{user: user}} ->
          conn
          |> configure_session(renew: true)
          |> put_session(:user_id, user.id)
          |> put_flash(:info, "Your space is ready. Make it weird.")
          |> redirect(to: "/")

        {:error, error} ->
          conn
          |> put_status(422)
          |> put_flash(:error, Helpers.error_message(error))
          |> render(:register,
            page_title: "Create your space",
            registration_mode: Accounts.registration_mode(),
            form: Map.take(params, ["email", "username", "invite_code"])
          )
      end
    else
      conn
      |> put_status(429)
      |> put_flash(:error, "Too many registration attempts. Please wait a minute.")
      |> render(:register,
        page_title: "Create your space",
        registration_mode: Accounts.registration_mode(),
        form: %{}
      )
    end
  end

  def new_session(conn, _params) do
    render(conn, :login, page_title: "Log in", form: %{})
  end

  def create_session(conn, params) do
    if RateLimit.allowed?("login:" <> Helpers.remote_ip(conn), 10, 60_000) do
      case Accounts.authenticate(Map.get(params, "email", ""), Map.get(params, "password", "")) do
        {:ok, user} ->
          target = Helpers.safe_return_to(get_session(conn, :return_to), "/")

          conn
          |> configure_session(renew: true)
          |> put_session(:user_id, user.id)
          |> Plug.Conn.delete_session(:return_to)
          |> put_flash(:info, "Welcome back.")
          |> redirect(to: target)

        {:error, _} ->
          conn
          |> put_status(401)
          |> put_flash(:error, "Email or password is incorrect.")
          |> render(:login,
            page_title: "Log in",
            form: %{"email" => Map.get(params, "email", "")}
          )
      end
    else
      conn
      |> put_status(429)
      |> put_flash(:error, "Too many login attempts. Please wait a minute.")
      |> render(:login, page_title: "Log in", form: %{})
    end
  end

  def delete_session(conn, _params) do
    conn
    |> clear_session()
    |> put_flash(:info, "Logged out.")
    |> redirect(to: "/")
  end
end
