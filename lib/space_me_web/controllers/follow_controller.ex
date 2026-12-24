defmodule SpaceMeWeb.FollowController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Federation.Actors
  alias SpaceMe.{RateLimit, Social}
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def create(conn, params) do
    actor = conn.assigns.current_actor

    if RateLimit.allowed?("remote-follow:" <> actor.id, 20, 60_000) do
      result =
        with {:ok, target} <- Actors.resolve(Map.get(params, "actor", "")),
             do: Social.Service.follow(actor, target)

      Helpers.redirect_with_result(conn, result, "Follow request sent.", "/explore")
    else
      conn
      |> put_flash(:error, "Too many follow attempts. Please wait a minute.")
      |> redirect(to: "/explore")
    end
  end
end
