defmodule SpaceMeWeb.SessionControllerTest do
  use SpaceMeWeb.ConnCase

  alias SpaceMe.Factory

  test "registration creates the first administrator and a session", %{conn: conn} do
    conn = post(conn, ~p"/register", Factory.registration_params("firstuser"))
    assert redirected_to(conn) == "/"

    conn = conn |> recycle() |> get(~p"/")
    response = html_response(conn, 200)
    assert response =~ "Your space. Your rules."
    assert response =~ "Admin"
  end

  test "registration rejects a short password", %{conn: conn} do
    params = %{
      Factory.registration_params("shorty")
      | "password" => "short",
        "password_confirmation" => "short"
    }

    conn = post(conn, ~p"/register", params)
    assert html_response(conn, 422) =~ "Password must be at least 12 characters."
  end

  test "login accepts valid credentials and rejects invalid ones", %{conn: conn} do
    account = Factory.register_user("loginuser")

    conn = post(conn, ~p"/login", %{"email" => account.email, "password" => "wrong-password"})
    assert html_response(conn, 401) =~ "Email or password is incorrect."

    conn = post(conn, ~p"/login", %{"email" => account.email, "password" => account.password})
    assert redirected_to(conn) == "/"
  end

  test "private pages require authentication", %{conn: conn} do
    conn = get(conn, ~p"/settings/profile")
    assert redirected_to(conn) == "/login"
  end
end
