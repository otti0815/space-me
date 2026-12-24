defmodule SpaceMe.Federation.Actors do
  alias SpaceMe.Federation.{Actor, SafeHTTP}
  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMe.{Sanitize, URLs}

  @update_fields [
    :display_name,
    :bio,
    :inbox_url,
    :shared_inbox_url,
    :public_key_pem,
    :avatar_url,
    :banner_url
  ]

  def resolve(value) do
    value = String.trim(value)

    cond do
      URLs.valid_http_url?(value) ->
        fetch_by_uri(value, refresh: true)

      match = Regex.run(~r/^@?([^@\s]+)@([^@\s]+)$/, value) ->
        [_, username, domain] = match
        resolve_handle(username, domain)

      true ->
        {:error, "Enter a profile URL or @username@domain."}
    end
  end

  def fetch_by_uri(uri, opts \\ []) do
    if local_uri?(uri) do
      local_by_uri(uri)
    else
      case Actor |> Ash.Query.for_read(:by_uri, %{uri: uri}) |> Ash.read_one() do
        {:ok, %Actor{} = actor} ->
          if Keyword.get(opts, :refresh, false), do: fetch_remote(uri), else: {:ok, actor}

        _ ->
          fetch_remote(uri)
      end
    end
  end

  def inbox_for(%Actor{shared_inbox_url: shared}) when is_binary(shared), do: shared

  def inbox_for(%Actor{inbox_url: inbox}) when is_binary(inbox), do: inbox
  def inbox_for(_), do: nil

  defp resolve_handle(username, domain) do
    query = URI.encode_query(%{"resource" => "acct:#{username}@#{domain}"})
    url = "https://#{domain}/.well-known/webfinger?#{query}"

    with {:ok, document} <- SafeHTTP.get_json(url),
         {:ok, actor_uri} <- actor_uri_from_webfinger(document) do
      fetch_remote(actor_uri)
    end
  end

  defp actor_uri_from_webfinger(document) do
    link =
      document
      |> Map.get("links", [])
      |> Enum.find(fn link ->
        link["rel"] == "self" and
          (is_nil(link["type"]) or String.contains?(link["type"], "activity+json") or
             String.contains?(link["type"], "ld+json"))
      end)

    case link do
      %{"href" => href} when is_binary(href) -> {:ok, href}
      _ -> {:error, "WebFinger response has no ActivityPub actor link."}
    end
  end

  defp fetch_remote(uri) do
    with :ok <- validate_actor_uri(uri),
         :ok <- ensure_domain_allowed(uri),
         {:ok, document} <- SafeHTTP.get_json(uri),
         {:ok, attrs} <- remote_attrs(document) do
      case Actor |> Ash.Query.for_read(:by_uri, %{uri: uri}) |> Ash.read_one() do
        {:ok, %Actor{} = actor} ->
          actor
          |> Ash.update(Map.take(attrs, @update_fields), action: :update)

        _ ->
          Ash.create(Actor, attrs, action: :create)
      end
    end
  end

  defp remote_attrs(document) do
    with {:ok, uri} <- fetch_string(document, "id"),
         :ok <- validate_actor_uri(uri),
         {:ok, inbox} <- fetch_string(document, "inbox"),
         {:ok, public_key} <- public_key(document),
         {:ok, username} <- fetch_username(document, uri) do
      domain = URI.parse(uri).host

      attrs = %{
        uri: uri,
        username: username,
        domain: domain,
        display_name: presence(Sanitize.plain_text(document["name"]), username),
        bio: Sanitize.plain_text(document["summary"]),
        inbox_url: inbox,
        shared_inbox_url: get_in(document, ["endpoints", "sharedInbox"]),
        public_key_pem: public_key,
        private_key_pem: nil,
        is_local: false,
        user_id: nil,
        avatar_url: media_url(document["icon"]),
        banner_url: media_url(document["image"]),
        profile_song_url: nil,
        profile_song_title: "",
        profile_song_external_url: nil,
        accent_color: "#ff4fd8",
        background_color: "#10152f",
        text_color: "#f7f5ff",
        font_family: :system,
        layout: :cosmic
      }

      {:ok, attrs}
    end
  end

  defp public_key(document) do
    key = document["publicKey"]
    key = if is_list(key), do: List.first(key), else: key

    case key do
      %{"publicKeyPem" => pem} when is_binary(pem) -> {:ok, pem}
      _ -> {:error, "Remote actor has no public key."}
    end
  end

  defp fetch_username(document, uri) do
    case document["preferredUsername"] do
      username when is_binary(username) and username != "" ->
        {:ok, normalize_username(username)}

      _ ->
        {:ok,
         uri
         |> URI.parse()
         |> Map.get(:path, "")
         |> String.split("/")
         |> List.last()
         |> normalize_username()}
    end
  end

  defp fetch_string(document, key) do
    case document[key] do
      value when is_binary(value) and value != "" -> {:ok, value}
      _ -> {:error, "Remote actor is missing #{key}."}
    end
  end

  defp ensure_domain_allowed(uri) do
    if Moderation.domain_blocked?(URI.parse(uri).host),
      do: {:error, "Remote domain is blocked."},
      else: :ok
  end

  defp validate_actor_uri(uri) do
    if URLs.valid_http_url?(uri), do: :ok, else: {:error, "Invalid remote actor URI."}
  end

  defp local_uri?(uri), do: String.starts_with?(uri, URLs.base_url() <> "/ap/actors/")

  defp local_by_uri(uri) do
    username =
      uri
      |> String.replace_prefix(URLs.base_url() <> "/ap/actors/", "")
      |> String.split("/")
      |> hd()
      |> URI.decode_www_form()

    Actor
    |> Ash.Query.for_read(:local_by_username, %{username: username})
    |> Ash.read_one()
  end

  defp normalize_username(value) do
    normalized =
      value
      |> String.replace(~r/[^a-zA-Z0-9_.-]/, "-")
      |> String.slice(0, 64)

    if normalized == "",
      do: "user-" <> String.slice(Ash.UUID.generate(), 0, 8),
      else: normalized
  end

  defp media_url(%{"url" => url}) when is_binary(url), do: url
  defp media_url([%{"url" => url} | _]), do: url
  defp media_url(url) when is_binary(url), do: url
  defp media_url(_), do: nil

  defp presence("", fallback), do: fallback
  defp presence(value, _), do: value
end
