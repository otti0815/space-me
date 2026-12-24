defmodule SpaceMeWeb.MediaController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Social.Media

  def content(conn, %{"id" => id}) do
    case Ash.get(Media, id) do
      {:ok, %Media{storage_path: path, media_type: media_type}} when is_binary(path) ->
        if File.exists?(path) do
          conn
          |> put_resp_content_type(media_type)
          |> put_resp_header("cache-control", "public, max-age=31536000, immutable")
          |> put_resp_header("x-content-type-options", "nosniff")
          |> send_file(200, path)
        else
          send_resp(conn, 404, "Not Found")
        end

      _ ->
        send_resp(conn, 404, "Not Found")
    end
  end
end
