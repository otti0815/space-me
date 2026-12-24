defmodule SpaceMeWeb.AdminController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Accounts.Service
  alias SpaceMe.Moderation.Report
  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def index(conn, _params) do
    render(conn, :index,
      page_title: "Moderation",
      registration_mode: Service.registration_mode(),
      reports: Moderation.list_reports(),
      invites: Service.list_invites(),
      domain_blocks: Moderation.list_domain_blocks()
    )
  end

  def update_settings(conn, params) do
    params
    |> Map.get("registration_mode", "open")
    |> Service.set_registration_mode()
    |> then(&Helpers.redirect_with_result(conn, &1, "Registration settings saved.", "/admin"))
  end

  def create_invite(conn, params) do
    conn.assigns.current_user
    |> Service.create_invite(expiry_days(params["expires_in_days"]))
    |> then(&Helpers.redirect_with_result(conn, &1, "Invite created.", "/admin"))
  end

  def update_report(conn, %{"id" => id} = params) do
    with {:ok, %Report{} = report} <- Ash.get(Report, id) do
      report
      |> Moderation.set_report_status(Map.get(params, "status", "open"))
      |> then(&Helpers.redirect_with_result(conn, &1, "Report updated.", "/admin"))
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def create_domain_block(conn, params) do
    params
    |> Moderation.add_domain_block()
    |> then(&Helpers.redirect_with_result(conn, &1, "Domain blocked.", "/admin"))
  end

  def delete_domain_block(conn, %{"id" => id}) do
    id
    |> Moderation.remove_domain_block()
    |> then(&Helpers.redirect_with_result(conn, &1, "Domain block removed.", "/admin"))
  end

  defp expiry_days(value) do
    case Integer.parse(to_string(value)) do
      {days, _} -> days
      _ -> 7
    end
  end
end
