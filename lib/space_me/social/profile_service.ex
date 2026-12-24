defmodule SpaceMe.Social.ProfileService do
  alias SpaceMe.Social.Media
  alias SpaceMe.{MediaStore, URLs}

  def update(actor, params, uploads \\ %{}) do
    with {:ok, external_url} <- optional_url(params, "profile_song_external_url"),
         {:ok, song_url} <- optional_url(params, "profile_song_url"),
         {:ok, attrs} <- profile_attrs(actor, params, external_url, song_url),
         {:ok, attrs} <- store_uploads(actor, params, uploads, attrs) do
      Ash.update(actor, attrs, action: :update)
    end
  end

  defp profile_attrs(actor, params, external_url, song_url) do
    attrs = %{
      display_name: presence(Map.get(params, "display_name", actor.display_name), actor.username),
      bio: Map.get(params, "bio", actor.bio),
      accent_color: Map.get(params, "accent_color", actor.accent_color),
      background_color: Map.get(params, "background_color", actor.background_color),
      text_color: Map.get(params, "text_color", actor.text_color),
      font_family: parse_font(Map.get(params, "font_family", to_string(actor.font_family))),
      layout: parse_layout(Map.get(params, "layout", to_string(actor.layout))),
      profile_song_title: Map.get(params, "profile_song_title", actor.profile_song_title),
      profile_song_external_url: external_url || actor.profile_song_external_url,
      profile_song_url: song_url || actor.profile_song_url
    }

    attrs =
      if params["remove_avatar"] == "true", do: Map.put(attrs, :avatar_url, nil), else: attrs

    attrs =
      if params["remove_banner"] == "true", do: Map.put(attrs, :banner_url, nil), else: attrs

    attrs =
      if params["remove_music"] == "true",
        do:
          Map.merge(attrs, %{
            profile_song_url: nil,
            profile_song_title: "",
            profile_song_external_url: nil
          }),
        else: attrs

    {:ok, attrs}
  end

  defp store_uploads(actor, params, uploads, attrs) do
    Enum.reduce_while(uploads, {:ok, attrs}, fn {field, upload}, {:ok, current} ->
      with {:ok, usage, kind, attribute} <- upload_target(field),
           {:ok, ^kind} <- MediaStore.kind_for_upload(upload),
           {:ok, stored} <- MediaStore.store(upload, kind),
           {:ok, media} <- create_media(actor, params, usage, kind, stored) do
        {:cont, {:ok, Map.put(current, attribute, URLs.media_url(media))}}
      else
        {:ok, _other_kind} -> {:halt, {:error, "The upload does not match its profile field."}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp create_media(actor, params, usage, kind, stored) do
    title =
      if usage == :profile_track do
        Map.get(params, "profile_song_title", "")
      else
        ""
      end

    Ash.create(
      Media,
      Map.merge(stored, %{
        owner_id: actor.id,
        post_id: nil,
        kind: kind,
        usage: usage,
        url: nil,
        alt: "",
        title: title,
        external_url: nil
      }),
      action: :create
    )
  end

  defp upload_target("avatar"), do: {:ok, :avatar, :image, :avatar_url}
  defp upload_target("banner"), do: {:ok, :banner, :image, :banner_url}
  defp upload_target("profile_track"), do: {:ok, :profile_track, :audio, :profile_song_url}
  defp upload_target(_), do: {:error, "Unknown profile upload field."}

  defp optional_url(params, key) do
    case params |> Map.get(key, "") |> String.trim() do
      "" ->
        {:ok, nil}

      value ->
        cond do
          URLs.valid_http_url?(value) -> {:ok, value}
          String.starts_with?(value, "/media/") -> {:ok, value}
          true -> {:error, "Invalid URL in #{key}."}
        end
    end
  end

  defp parse_font(value) when value in ["system", :system], do: :system
  defp parse_font(value) when value in ["serif", :serif], do: :serif
  defp parse_font(value) when value in ["monospace", :monospace], do: :monospace
  defp parse_font(value) when value in ["rounded", :rounded], do: :rounded
  defp parse_font(_), do: :system

  defp parse_layout(value) when value in ["cosmic", :cosmic], do: :cosmic
  defp parse_layout(value) when value in ["console", :console], do: :console
  defp parse_layout(value) when value in ["bedroom", :bedroom], do: :bedroom
  defp parse_layout(_), do: :cosmic

  defp presence("", fallback), do: fallback
  defp presence(nil, fallback), do: fallback
  defp presence(value, _), do: value
end
