defmodule SpaceMeWeb.ActivityPubControllerTest do
  use SpaceMeWeb.ConnCase

  alias SpaceMe.Factory
  alias SpaceMe.Federation.HttpSignatures
  alias SpaceMe.URLs

  setup do
    account = Factory.register_user("federated")
    post = Factory.create_post(account.actor, "Hello federation")
    {:ok, account: account, post: post}
  end

  test "webfinger and actor documents are discoverable", %{conn: conn, account: account} do
    username = account.actor.username

    conn = get(conn, "/.well-known/webfinger?resource=acct%3A#{username}%40space.test")
    document = Jason.decode!(conn.resp_body)
    assert document["subject"] == "acct:#{username}@space.test"
    assert Enum.any?(document["links"], &(&1["href"] == URLs.actor_url(account.actor)))

    conn = get(conn, "/ap/actors/#{username}")
    document = Jason.decode!(conn.resp_body)
    assert document["type"] == "Person"
    assert document["preferredUsername"] == username
    assert document["publicKey"]["publicKeyPem"] =~ "BEGIN RSA PUBLIC KEY"
  end

  test "outbox and post objects expose activities", %{conn: conn, account: account, post: post} do
    conn = get(conn, "/ap/actors/#{account.actor.username}/outbox/page")
    document = Jason.decode!(conn.resp_body)
    assert document["type"] == "OrderedCollectionPage"
    assert [%{"type" => "Create", "object" => %{"type" => "Note"}}] = document["orderedItems"]

    conn = get(conn, "/ap/posts/#{post.id}")
    document = Jason.decode!(conn.resp_body)
    assert document["type"] == "Note"
    assert document["content"] == "Hello federation"
  end

  test "nodeinfo advertises ActivityPub", %{conn: conn} do
    conn = get(conn, "/nodeinfo/2.1")
    document = Jason.decode!(conn.resp_body)
    assert document["protocols"] == ["activitypub"]
    assert document["software"]["name"] == "space-me"
  end

  test "a correctly signed inbox request is accepted", %{conn: conn, account: account} do
    body =
      Jason.encode!(%{
        "id" => "https://space.test/ap/activities/1",
        "type" => "Delete",
        "actor" => URLs.actor_url(account.actor),
        "object" => "https://space.test/ap/posts/missing"
      })

    conn = signed_post(conn, account.actor, body)
    assert response(conn, 202) =~ "accepted"
  end

  test "a tampered inbox body is rejected", %{conn: conn, account: account} do
    body =
      Jason.encode!(%{
        "id" => "https://space.test/ap/activities/2",
        "type" => "Delete",
        "actor" => URLs.actor_url(account.actor),
        "object" => "https://space.test/ap/posts/missing"
      })

    conn = signed_post(conn, account.actor, body, body <> " ")
    assert response(conn, 401) =~ "Invalid HTTP signature"
  end

  defp signed_post(conn, actor, signing_body, request_body \\ nil) do
    headers =
      HttpSignatures.sign_request(actor, :post, "https://space.test/ap/inbox", signing_body)

    conn = %{conn | host: "space.test", scheme: :https, port: 443}

    conn =
      Enum.reduce(headers, conn, fn
        {"host", value}, acc ->
          %{acc | req_headers: [{"host", value} | acc.req_headers]}

        {name, value}, acc ->
          Plug.Conn.put_req_header(acc, name, value)
      end)

    post(conn, "/ap/inbox", request_body || signing_body)
  end
end
