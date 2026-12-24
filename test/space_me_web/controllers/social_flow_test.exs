defmodule SpaceMeWeb.SocialFlowTest do
  use SpaceMeWeb.ConnCase

  alias SpaceMe.Factory
  alias SpaceMe.Social.Service, as: Social

  setup do
    {:ok, author: Factory.register_user("author"), other: Factory.register_user("other")}
  end

  test "posting renders escaped content", %{conn: conn, author: author} do
    conn =
      conn
      |> Factory.login(author)
      |> post(~p"/posts", %{
        "content" => "Hello <script>alert(1)</script>",
        "content_warning" => "",
        "visibility" => "public"
      })

    path = redirected_to(conn)
    assert path =~ "/posts/"

    response = conn |> recycle() |> get(path) |> html_response(200)
    assert response =~ "Hello &lt;script&gt;alert(1)&lt;/script&gt;"
    refute response =~ "<script>alert(1)</script>"
  end

  test "follow, reactions, guestbook, and top friends work", %{
    conn: conn,
    author: author,
    other: other
  } do
    post = Factory.create_post(author.actor)

    conn = conn |> Factory.login(other) |> post("/posts/#{post.id}/like")
    assert redirected_to(conn) == "/posts/#{post.id}"

    conn = conn |> recycle() |> Factory.login(other) |> post("/posts/#{post.id}/boost")
    assert redirected_to(conn) == "/posts/#{post.id}"

    conn =
      conn |> recycle() |> Factory.login(other) |> post("/users/#{author.actor.username}/follow")

    assert redirected_to(conn) == "/users/#{author.actor.username}"

    conn =
      conn
      |> recycle()
      |> Factory.login(other)
      |> post("/users/#{author.actor.username}/guestbook", %{"body" => "Cool space!"})

    assert redirected_to(conn) == "/users/#{author.actor.username}"

    conn =
      conn
      |> recycle()
      |> Factory.login(other)
      |> patch("/settings/top-friends", %{"usernames" => author.actor.username})

    assert redirected_to(conn) == "/settings/profile"

    author_response =
      conn
      |> recycle()
      |> Factory.login(other)
      |> get("/users/#{author.actor.username}")
      |> html_response(200)

    assert author_response =~ "Cool space!"

    other_response =
      conn
      |> recycle()
      |> Factory.login(other)
      |> get("/users/#{other.actor.username}")
      |> html_response(200)

    assert other_response =~ author.actor.display_name
  end

  test "only the author can delete a post", %{conn: conn, author: author, other: other} do
    post = Factory.create_post(author.actor)

    conn = conn |> Factory.login(other) |> delete("/posts/#{post.id}")
    assert redirected_to(conn) == "/"
    assert conn |> recycle() |> get("/posts/#{post.id}") |> html_response(200)

    conn = conn |> recycle() |> Factory.login(author) |> delete("/posts/#{post.id}")
    assert redirected_to(conn) == "/"
    assert conn |> recycle() |> get("/posts/#{post.id}") |> response(404)
  end

  test "followers-only posts cannot be read or liked by strangers", %{
    conn: conn,
    author: author,
    other: other
  } do
    {:ok, post} =
      Social.create_post(author.actor, %{
        "content" => "Followers only",
        "content_warning" => "",
        "visibility" => "followers"
      })

    assert {:error, _} = Social.toggle_like(other.actor, post.id)
    assert conn |> Factory.login(other) |> get("/posts/#{post.id}") |> response(404)

    assert conn
           |> recycle()
           |> Factory.login(author)
           |> get("/posts/#{post.id}")
           |> html_response(200)
  end

  test "invalid visibility is rejected", %{author: author} do
    assert {:error, "Invalid post visibility."} =
             Social.create_post(author.actor, %{
               "content" => "Do not default to public",
               "visibility" => "private"
             })
  end
end
