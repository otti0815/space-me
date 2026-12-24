defmodule SpaceMeWeb.PageController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Social.Service, as: Social

  def home(conn, _params) do
    case conn.assigns.current_actor do
      nil ->
        render(conn, :landing,
          page_title: "Your corner of the social web",
          entries: Social.timeline(nil, :local)
        )

      actor ->
        render(conn, :home,
          page_title: "Home",
          entries: Social.timeline(actor, :home)
        )
    end
  end

  def explore(conn, _params) do
    render(conn, :explore,
      page_title: "Explore local spaces",
      entries: Social.timeline(conn.assigns.current_actor, :local)
    )
  end

  def notifications(conn, _params) do
    actor = conn.assigns.current_actor
    notifications = Social.notifications(actor)
    Social.mark_notifications_read(actor)

    render(conn, :notifications,
      page_title: "Notifications",
      notifications: notifications
    )
  end
end
