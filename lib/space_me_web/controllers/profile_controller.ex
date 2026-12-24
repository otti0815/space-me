defmodule SpaceMeWeb.ProfileController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Federation.Actor
  alias SpaceMe.{RateLimit, Social}
  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def show(conn, %{"username" => username}) do
    case Social.Service.local_actor(username) do
      {:ok, %Actor{} = profile} ->
        viewer = conn.assigns.current_actor

        render(conn, :show,
          page_title: profile.display_name,
          profile: profile,
          counts: Social.Service.counts(profile),
          entries: Social.Service.timeline(viewer, {:profile, profile}),
          guestbook_entries: Social.Service.guestbook_entries(profile),
          top_friends: Social.Service.top_friends(profile),
          following: viewer && Social.Service.following?(viewer, profile),
          blocked: viewer && Moderation.blocked?(viewer, profile.id),
          muted: viewer && Moderation.muted?(viewer, profile.id)
        )

      _ ->
        send_resp(conn, 404, "Not Found")
    end
  end

  def follow(conn, %{"username" => username}) do
    target_action(conn, username, fn target ->
      actor = conn.assigns.current_actor

      if RateLimit.allowed?("follow:" <> actor.id, 30, 60_000) do
        actor
        |> Social.Service.follow(target)
        |> then(&Helpers.redirect_with_result(conn, &1, "Follow updated.", profile_path(target)))
      else
        conn
        |> put_flash(:error, "Too many follow attempts. Please wait a minute.")
        |> redirect(to: profile_path(target))
      end
    end)
  end

  def unfollow(conn, %{"username" => username}) do
    target_action(conn, username, fn target ->
      conn.assigns.current_actor
      |> Social.Service.unfollow(target)
      |> then(&Helpers.redirect_with_result(conn, &1, "Follow removed.", profile_path(target)))
    end)
  end

  def guestbook(conn, %{"username" => username} = params) do
    target_action(conn, username, fn target ->
      actor = conn.assigns.current_actor

      if RateLimit.allowed?("guestbook:" <> actor.id, 10, 60_000) do
        actor
        |> Social.Service.add_guestbook_entry(target, Map.get(params, "body", ""))
        |> then(
          &Helpers.redirect_with_result(conn, &1, "Guestbook signed.", profile_path(target))
        )
      else
        conn
        |> put_flash(:error, "Too many guestbook entries. Please wait a minute.")
        |> redirect(to: profile_path(target))
      end
    end)
  end

  def report(conn, %{"username" => username} = params) do
    target_action(conn, username, fn target ->
      conn.assigns.current_actor
      |> Moderation.report(target, nil, params)
      |> then(
        &Helpers.redirect_with_result(
          conn,
          &1,
          "Report sent to the moderators.",
          profile_path(target)
        )
      )
    end)
  end

  def block(conn, %{"username" => username}) do
    target_action(conn, username, fn target ->
      conn.assigns.current_actor
      |> Moderation.block(target)
      |> then(&Helpers.redirect_with_result(conn, &1, "Profile blocked.", profile_path(target)))
    end)
  end

  def unblock(conn, %{"username" => username}) do
    target_action(conn, username, fn target ->
      conn.assigns.current_actor
      |> Moderation.unblock(target)
      |> then(&Helpers.redirect_with_result(conn, &1, "Profile unblocked.", profile_path(target)))
    end)
  end

  def mute(conn, %{"username" => username}) do
    target_action(conn, username, fn target ->
      conn.assigns.current_actor
      |> Moderation.mute(target)
      |> then(&Helpers.redirect_with_result(conn, &1, "Profile muted.", profile_path(target)))
    end)
  end

  def unmute(conn, %{"username" => username}) do
    target_action(conn, username, fn target ->
      conn.assigns.current_actor
      |> Moderation.unmute(target)
      |> then(&Helpers.redirect_with_result(conn, &1, "Profile unmuted.", profile_path(target)))
    end)
  end

  defp target_action(conn, username, fun) do
    case Social.Service.local_actor(username) do
      {:ok, %Actor{} = target} -> fun.(target)
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  defp profile_path(actor), do: "/users/" <> URI.encode_www_form(actor.username)
end
