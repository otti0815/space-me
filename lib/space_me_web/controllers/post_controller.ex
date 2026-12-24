defmodule SpaceMeWeb.PostController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMe.{RateLimit, Social}
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def create(conn, params) do
    actor = conn.assigns.current_actor

    if RateLimit.allowed?("post:" <> actor.id, 30, 60_000) do
      uploads = normalize_uploads(params)

      case Social.Service.create_post(actor, params, uploads) do
        {:ok, post} ->
          conn
          |> put_flash(:info, "Posted into the void.")
          |> redirect(to: "/posts/" <> post.id)

        {:error, error} ->
          conn
          |> put_flash(:error, Helpers.error_message(error))
          |> Helpers.redirect_back("/")
      end
    else
      conn
      |> put_flash(:error, "Too many posts. Please wait a minute.")
      |> redirect(to: "/")
    end
  end

  def show(conn, %{"id" => id}) do
    viewer = conn.assigns.current_actor

    with {:ok, %Social.Post{} = post} <- Social.Service.get_post(id),
         true <- Social.Service.can_view_post?(viewer, post),
         %{} = entry <- Social.Service.present_post(post, viewer) do
      render(conn, :show, page_title: "Post", entry: entry)
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def like(conn, %{"id" => id}) do
    conn.assigns.current_actor
    |> Social.Service.toggle_like(id)
    |> then(&Helpers.redirect_with_result(conn, &1, "Reaction updated.", "/posts/" <> id))
  end

  def boost(conn, %{"id" => id}) do
    conn.assigns.current_actor
    |> Social.Service.toggle_boost(id)
    |> then(&Helpers.redirect_with_result(conn, &1, "Boost updated.", "/posts/" <> id))
  end

  def delete(conn, %{"id" => id}) do
    conn.assigns.current_actor
    |> Social.Service.delete_post(id)
    |> then(&Helpers.redirect_with_result(conn, &1, "Post deleted.", "/"))
  end

  def report(conn, %{"id" => id} = params) do
    case Social.Service.get_post(id) do
      {:ok, %Social.Post{} = post} ->
        conn.assigns.current_actor
        |> Moderation.report(post.author, post, params)
        |> then(
          &Helpers.redirect_with_result(
            conn,
            &1,
            "Report sent to the moderators.",
            "/posts/" <> id
          )
        )

      _ ->
        send_resp(conn, 404, "Not Found")
    end
  end

  defp normalize_uploads(params) do
    alts = Map.get(params, "media_alt", [])

    params
    |> Map.get("media", [])
    |> List.wrap()
    |> Enum.with_index()
    |> Enum.flat_map(fn {upload, index} ->
      case upload do
        %Plug.Upload{} -> [%{upload: upload, alt: alt_at(alts, index)}]
        _ -> []
      end
    end)
  end

  defp alt_at(alts, index) when is_list(alts), do: Enum.at(alts, index, "")
  defp alt_at(alt, 0) when is_binary(alt), do: alt
  defp alt_at(_, _), do: ""
end
