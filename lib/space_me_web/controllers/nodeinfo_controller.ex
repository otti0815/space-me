defmodule SpaceMeWeb.NodeinfoController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Accounts.{Service, User}
  alias SpaceMe.URLs

  def discovery(conn, _params) do
    json(conn, %{
      links: [
        %{
          rel: "http://nodeinfo.diaspora.software/ns/schema/2.1",
          href: URLs.base_url() <> "/nodeinfo/2.1"
        }
      ]
    })
  end

  def show(conn, _params) do
    json(conn, %{
      version: "2.1",
      software: %{
        name: "space-me",
        version: Application.spec(:space_me, :vsn) |> to_string()
      },
      protocols: ["activitypub"],
      usage: %{users: %{total: Ash.count!(User)}},
      openRegistrations: Service.registration_mode() == :open,
      metadata: %{
        nodeName: "Space Me",
        nodeDescription:
          "Independent places for people and their weird little corners of the web."
      }
    })
  end
end
