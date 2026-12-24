defmodule SpaceMe.URLs do
  def base_url do
    :space_me
    |> Application.fetch_env!(:app_url)
    |> String.trim_trailing("/")
  end

  def local_domain do
    base_url()
    |> URI.parse()
    |> Map.fetch!(:host)
  end

  def local_actor_url(username) do
    base_url() <> "/ap/actors/" <> URI.encode_www_form(username)
  end

  def actor_url(%{is_local: true, username: username}), do: local_actor_url(username)
  def actor_url(%{uri: uri}), do: uri

  def profile_url(%{is_local: true, username: username}) do
    base_url() <> "/users/" <> URI.encode_www_form(username)
  end

  def profile_url(%{uri: uri}), do: uri

  def post_url(%{remote_uri: nil, id: id}), do: base_url() <> "/ap/posts/" <> id
  def post_url(%{remote_uri: uri}), do: uri
  def post_url(%{id: id}), do: base_url() <> "/ap/posts/" <> id

  def local_post_activity_url(id), do: base_url() <> "/ap/posts/" <> id <> "/activity"

  def media_url(%{storage_path: nil, url: url}), do: url
  def media_url(%{id: id}), do: base_url() <> "/media/" <> id <> "/content"
  def media_url(%{url: url}), do: url

  def valid_http_url?(value) when is_binary(value) do
    if String.length(value) <= 2048 do
      uri = URI.parse(value)

      uri.scheme in ["http", "https"] and is_binary(uri.host) and uri.host != "" and
        is_nil(uri.userinfo)
    else
      false
    end
  rescue
    _ -> false
  end

  def valid_http_url?(_), do: false
end
