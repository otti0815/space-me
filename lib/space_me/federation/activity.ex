defmodule SpaceMe.Federation.Activity do
  alias SpaceMe.{Sanitize, URLs}

  @context "https://www.w3.org/ns/activitystreams"
  @public "https://www.w3.org/ns/activitystreams#Public"

  def actor_json(actor) do
    compact(%{
      "@context" => [@context, "https://w3id.org/security/v1"],
      "id" => URLs.actor_url(actor),
      "type" => "Person",
      "preferredUsername" => actor.username,
      "name" => actor.display_name,
      "summary" => Sanitize.activity_html(actor.bio),
      "url" => URLs.profile_url(actor),
      "inbox" => URLs.actor_url(actor) <> "/inbox",
      "outbox" => URLs.actor_url(actor) <> "/outbox",
      "followers" => URLs.actor_url(actor) <> "/followers",
      "icon" => actor.avatar_url && %{"type" => "Image", "url" => actor.avatar_url},
      "image" => actor.banner_url && %{"type" => "Image", "url" => actor.banner_url},
      "endpoints" => %{"sharedInbox" => URLs.base_url() <> "/ap/inbox"},
      "publicKey" => %{
        "id" => URLs.actor_url(actor) <> "#main-key",
        "owner" => URLs.actor_url(actor),
        "publicKeyPem" => actor.public_key_pem
      }
    })
  end

  def note_json(post) do
    {to, cc} = audience(post)

    compact(%{
      "@context" => @context,
      "id" => URLs.post_url(post),
      "type" => "Note",
      "attributedTo" => URLs.actor_url(post.author),
      "content" => Sanitize.activity_html(post.content),
      "published" => DateTime.to_iso8601(post.published_at || post.inserted_at),
      "to" => to,
      "cc" => cc,
      "inReplyTo" => reply_uri(post),
      "sensitive" => post.content_warning != "",
      "summary" => presence(post.content_warning),
      "attachment" => Enum.map(post.media, &attachment_json/1),
      "url" => post_url(post)
    })
  end

  def create_json(post) do
    note = note_json(post)

    %{
      "@context" => @context,
      "id" => URLs.local_post_activity_url(post.id),
      "type" => "Create",
      "actor" => URLs.actor_url(post.author),
      "published" => DateTime.to_iso8601(post.published_at || post.inserted_at),
      "to" => note["to"],
      "cc" => note["cc"],
      "object" => note
    }
  end

  def public, do: @public
  def followers_url(actor), do: URLs.actor_url(actor) <> "/followers"
  def follow_url(id), do: URLs.base_url() <> "/ap/follows/" <> id
  def like_url(id), do: URLs.base_url() <> "/ap/likes/" <> id
  def boost_url(id), do: URLs.base_url() <> "/ap/boosts/" <> id

  defp attachment_json(media) do
    compact(%{
      "type" => if(media.kind == :image, do: "Image", else: "Audio"),
      "mediaType" => media.media_type,
      "url" => URLs.media_url(media),
      "name" => presence(media.title) || presence(media.alt)
    })
  end

  defp audience(%{visibility: :public, author: author}),
    do: {[@public], [followers_url(author)]}

  defp audience(%{visibility: :unlisted, author: author}),
    do: {[followers_url(author)], [@public]}

  defp audience(%{visibility: :followers, author: author}),
    do: {[followers_url(author)], []}

  defp reply_uri(%{reply_to_id: nil}), do: nil

  defp reply_uri(post) do
    case post.reply_to do
      %{remote_uri: uri} when is_binary(uri) -> uri
      %{id: id} -> URLs.base_url() <> "/ap/posts/" <> id
      _ -> URLs.base_url() <> "/ap/posts/" <> post.reply_to_id
    end
  end

  defp post_url(%{author: %{is_local: true}, id: id}), do: URLs.base_url() <> "/posts/" <> id
  defp post_url(post), do: URLs.post_url(post)

  defp compact(map) do
    map
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end

  defp presence(""), do: nil
  defp presence(value), do: value
end
