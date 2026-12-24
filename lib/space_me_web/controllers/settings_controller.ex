defmodule SpaceMeWeb.SettingsController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Social.{ProfileService, Service}
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def edit(conn, _params) do
    render(conn, :edit,
      page_title: "Profile settings",
      profile: conn.assigns.current_actor,
      top_friends: Service.top_friends(conn.assigns.current_actor)
    )
  end

  def update(conn, params) do
    uploads =
      params
      |> Map.take(["avatar", "banner", "profile_track"])
      |> Enum.filter(fn {_key, value} -> match?(%Plug.Upload{}, value) end)
      |> Map.new()

    conn.assigns.current_actor
    |> ProfileService.update(params, uploads)
    |> then(&Helpers.redirect_with_result(conn, &1, "Profile saved.", "/settings/profile"))
  end

  def update_top_friends(conn, params) do
    usernames = params |> Map.get("usernames", "") |> String.split(~r/[\n,]+/)

    conn.assigns.current_actor
    |> Service.update_top_friends(usernames)
    |> then(&Helpers.redirect_with_result(conn, &1, "Top friends updated.", "/settings/profile"))
  end
end
