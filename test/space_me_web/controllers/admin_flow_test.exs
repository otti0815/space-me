defmodule SpaceMeWeb.AdminFlowTest do
  use SpaceMeWeb.ConnCase

  alias SpaceMe.Accounts.Invite
  alias SpaceMe.Accounts.Service, as: Accounts
  alias SpaceMe.Factory
  alias SpaceMe.Moderation.{DomainBlock, Report}
  alias SpaceMe.Moderation.Service, as: Moderation

  setup do
    admin = Factory.register_user("admin")
    user = Factory.register_user("member")
    {:ok, admin: admin, user: user}
  end

  test "non-administrators cannot access moderation", %{conn: conn, user: user} do
    conn = conn |> Factory.login(user) |> get("/admin")
    assert response(conn, 403)
    assert Plug.Conn.get_resp_header(conn, "location") == ["/"]
    assert conn.halted
  end

  test "administrators manage invites, reports, and domain blocks", %{
    conn: conn,
    admin: admin,
    user: user
  } do
    conn = conn |> Factory.login(admin) |> get("/admin")
    assert html_response(conn, 200) =~ "Moderation"

    conn =
      conn
      |> recycle()
      |> Factory.login(admin)
      |> patch("/admin/settings", %{"registration_mode" => "invite"})

    assert redirected_to(conn) == "/admin"
    assert Accounts.registration_mode() == :invite

    conn =
      conn
      |> recycle()
      |> Factory.login(admin)
      |> post("/admin/invites", %{"expires_in_days" => "30"})

    assert redirected_to(conn) == "/admin"
    assert [%Invite{} = invite] = Invite |> Ash.Query.for_read(:read) |> Ash.read!()

    conn =
      conn
      |> recycle()
      |> post("/register", Factory.registration_params("invited"))

    assert html_response(conn, 422) =~ "Invite"

    params =
      "invited"
      |> Factory.registration_params()
      |> Map.put("invite_code", invite.code)

    conn = conn |> recycle() |> post("/register", params)
    assert redirected_to(conn) == "/"
    assert {:ok, _} = Accounts.authenticate("invited@example.com", "correct-horse-battery")

    assert {:ok, %Report{} = report} =
             Moderation.report(user.actor, admin.actor, nil, %{
               "reason" => "Spam",
               "details" => "Test report"
             })

    conn =
      conn
      |> recycle()
      |> Factory.login(admin)
      |> patch("/admin/reports/#{report.id}", %{"status" => "resolved"})

    assert redirected_to(conn) == "/admin"
    assert Ash.get!(Report, report.id).status == :resolved

    conn =
      conn
      |> recycle()
      |> Factory.login(admin)
      |> post("/admin/domain-blocks", %{
        "domain" => "blocked.example",
        "reason" => "Test block"
      })

    assert redirected_to(conn) == "/admin"
    assert Moderation.domain_blocked?("blocked.example")
    assert [%DomainBlock{} = block] = DomainBlock |> Ash.Query.for_read(:read) |> Ash.read!()

    conn =
      conn
      |> recycle()
      |> Factory.login(admin)
      |> delete("/admin/domain-blocks/#{block.id}")

    assert redirected_to(conn) == "/admin"
    refute Moderation.domain_blocked?("blocked.example")
  end
end
