defmodule SpaceMeWeb.PageControllerTest do
  use SpaceMeWeb.ConnCase

  test "GET / renders the landing page", %{conn: conn} do
    conn = get(conn, ~p"/")
    response = html_response(conn, 200)
    assert response =~ "Make yourself"
    assert response =~ "ActivityPub"
    assert response =~ "SPACE ME"
  end

  test "GET /explore renders the local timeline", %{conn: conn} do
    conn = get(conn, ~p"/explore")
    assert html_response(conn, 200) =~ "Explore this node"
  end

  test "GET /healthz checks the database", %{conn: conn} do
    conn = get(conn, ~p"/healthz")
    assert json_response(conn, 200) == %{"status" => "ok"}
  end
end
