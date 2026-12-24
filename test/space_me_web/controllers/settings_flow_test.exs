defmodule SpaceMeWeb.SettingsFlowTest do
  use SpaceMeWeb.ConnCase

  import Ash.Expr
  require Ash.Query

  alias SpaceMe.Factory
  alias SpaceMe.Federation.Actor
  alias SpaceMe.Social.Media

  setup do
    root = SpaceMe.MediaStore.root()
    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    {:ok, account: Factory.register_user("settings")}
  end

  test "settings require authentication", %{conn: conn} do
    conn = patch(conn, "/settings/profile", %{"display_name" => "Anonymous"})
    assert redirected_to(conn) == "/login"
    assert conn.halted
  end

  test "profile uploads are saved and served with their validated content type", %{
    conn: conn,
    account: account
  } do
    png = <<0x89, "PNG\r\n\x1A\n", 0, 0, 0, 0>>
    path = Path.join(SpaceMe.MediaStore.root(), "avatar-source.png")
    File.write!(path, png)

    conn =
      conn
      |> Factory.login(account)
      |> patch("/settings/profile", %{
        "display_name" => "Retro Reader",
        "bio" => "Personal homepage",
        "avatar" => %Plug.Upload{path: path, content_type: "image/png", filename: "avatar.png"}
      })

    assert redirected_to(conn) == "/settings/profile"
    assert Ash.get!(Actor, account.actor.id).display_name == "Retro Reader"

    assert [%Media{} = media] =
             Media
             |> Ash.Query.for_read(:read)
             |> Ash.Query.filter(expr(usage == :avatar))
             |> Ash.read!()

    conn = conn |> recycle() |> get("/media/#{media.id}/content")
    assert response(conn, 200) == png
    assert Plug.Conn.get_resp_header(conn, "content-type") == ["image/png; charset=utf-8"]
    assert Plug.Conn.get_resp_header(conn, "x-content-type-options") == ["nosniff"]
  end
end
