defmodule SpaceMe.Federation.Inbox do
  alias SpaceMe.Federation.{Activity, Actors, Actor, Outbox}
  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMe.Social.{Boost, Follow, Like, Media, Notification, Post}
  alias SpaceMe.Social.Service, as: Social
  alias SpaceMe.{Sanitize, URLs}

  def process(activity) when is_map(activity) do
    with {:ok, actor_uri} <- actor_uri(activity["actor"]),
         {:ok, %Actor{} = actor} <- Actors.fetch_by_uri(actor_uri),
         :ok <- ensure_domain_allowed(actor) do
      activity
      |> Map.get("type")
      |> dispatch(activity, actor)
      |> normalize()
    end
  end

  def process(_), do: {:error, "Invalid activity payload."}

  defp dispatch("Follow", activity, actor), do: handle_follow(activity, actor)
  defp dispatch("Accept", activity, actor), do: handle_accept(activity, actor)
  defp dispatch("Create", activity, actor), do: handle_create(activity, actor)
  defp dispatch("Like", activity, actor), do: handle_reaction(Like, :like, activity, actor)
  defp dispatch("Announce", activity, actor), do: handle_reaction(Boost, :boost, activity, actor)
  defp dispatch("Update", activity, actor), do: handle_update(activity, actor)
  defp dispatch("Delete", activity, actor), do: handle_delete(activity, actor)
  defp dispatch("Undo", activity, actor), do: handle_undo(activity, actor)
  defp dispatch(_, _, _), do: :ok

  defp handle_follow(activity, actor) do
    with {:ok, target_uri} <- object_uri(activity["object"]),
         {:ok, %Actor{} = target} <- Actors.fetch_by_uri(target_uri),
         true <- target.is_local || {:error, "Follow target is not a local actor."},
         true <- not Moderation.blocked?(target, actor.id) || {:error, "Follow is blocked."} do
      case follow_between(actor.id, target.id) do
        {:ok, nil} ->
          with {:ok, follow} <-
                 Ash.create(
                   Follow,
                   %{
                     follower_id: actor.id,
                     followed_id: target.id,
                     status: :accepted,
                     remote_activity_uri: activity["id"]
                   },
                   action: :create
                 ) do
            notify(target.id, actor.id, nil, :follow)
            Outbox.accept_follow(follow.id)
          end

        {:ok, follow} ->
          with {:ok, _} <- Ash.update(follow, %{status: :accepted}, action: :update) do
            Outbox.accept_follow(follow.id)
          end

        {:error, error} ->
          {:error, error}
      end
    end
  end

  defp handle_accept(activity, actor) do
    object = activity["object"]

    with %{} <- object,
         {:ok, follower_uri} <- actor_uri(object["actor"]),
         {:ok, %Actor{} = follower} <- Actors.fetch_by_uri(follower_uri),
         true <- follower.is_local || {:error, "Accepted follow has no local follower."},
         {:ok, %Follow{} = follow} <- follow_between(follower.id, actor.id) do
      Ash.update(follow, %{status: :accepted, remote_activity_uri: activity["id"]},
        action: :update
      )
    else
      {:ok, nil} -> {:error, "Accepted follow was not found."}
      {:error, error} -> {:error, error}
      _ -> {:error, "Invalid Accept activity."}
    end
  end

  defp handle_create(activity, %Actor{} = actor) do
    object = activity["object"]

    with %{} <- object,
         {:ok, object_uri} <- fetch_string(object, "id"),
         {:ok, attributed_to} <- actor_uri(object["attributedTo"]),
         true <-
           attributed_to == actor.uri || {:error, "Post author does not match activity actor."},
         {:ok, existing} <- Social.get_post_by_uri(object_uri) do
      if existing do
        update_remote_post(existing, object, actor)
      else
        insert_remote_post(object, object_uri, actor)
      end
    else
      {:error, error} -> {:error, error}
      _ -> {:error, "Invalid Create activity."}
    end
  end

  defp insert_remote_post(object, object_uri, actor) do
    content = Sanitize.plain_text(object["content"] || object["name"])
    attachments = List.wrap(object["attachment"])

    if content == "" and attachments == [] do
      {:error, "Remote post has no content or attachments."}
    else
      reply = object["inReplyTo"] |> object_uri() |> reply_id()

      with {:ok, post} <-
             Ash.create(
               Post,
               %{
                 author_id: actor.id,
                 reply_to_id: reply,
                 content: presence(content, "Shared media"),
                 content_warning: Sanitize.plain_text(object["summary"]),
                 visibility: visibility(object),
                 remote_uri: object_uri,
                 published_at: parse_datetime(object["published"])
               },
               action: :create
             ),
           :ok <- insert_attachments(post, actor, attachments) do
        notify_reply(post, actor)
        :ok
      end
    end
  end

  defp update_remote_post(%Post{} = post, object, actor) do
    if post.author_id == actor.id and is_binary(post.remote_uri) do
      content = Sanitize.plain_text(object["content"] || object["name"])

      if content == "" do
        {:error, "Remote update has no content."}
      else
        Ash.update(
          post,
          %{
            content: content,
            content_warning: Sanitize.plain_text(object["summary"]),
            visibility: visibility(object)
          },
          action: :update
        )
      end
    else
      {:error, "Remote actor cannot update this post."}
    end
  end

  defp handle_reaction(resource, kind, activity, actor) do
    with {:ok, post_uri} <- object_uri(activity["object"]),
         {:ok, %Post{} = post} <- Social.get_post_by_uri(post_uri),
         {:ok, existing} <- reaction_between(resource, actor.id, post.id) do
      if existing do
        :ok
      else
        with {:ok, _reaction} <-
               Ash.create(
                 resource,
                 %{
                   actor_id: actor.id,
                   post_id: post.id,
                   remote_activity_uri: activity["id"]
                 },
                 action: :create
               ) do
          notify(post.author_id, actor.id, post.id, kind)
          :ok
        end
      end
    else
      {:ok, nil} -> {:error, "Reacted post was not found."}
      {:error, error} -> {:error, error}
    end
  end

  defp handle_update(activity, actor) do
    object = activity["object"]

    case object_type(object) do
      "Person" ->
        with {:ok, uri} <- object_uri(object), do: Actors.fetch_by_uri(uri, refresh: true)

      "Note" ->
        with {:ok, uri} <- object_uri(object),
             {:ok, %Post{} = post} <- Social.get_post_by_uri(uri) do
          update_remote_post(post, object, actor)
        else
          {:ok, nil} -> :ok
          {:error, error} -> {:error, error}
        end

      _ ->
        :ok
    end
  end

  defp handle_delete(activity, actor) do
    with {:ok, uri} <- object_uri(activity["object"]) do
      cond do
        uri == actor.uri ->
          Ash.update(actor, %{deleted_at: now()}, action: :update)

        true ->
          case Social.get_post_by_uri(uri) do
            {:ok, %Post{author_id: author_id} = post} when author_id == actor.id ->
              Ash.update(post, %{deleted_at: now()}, action: :update)

            _ ->
              :ok
          end
      end
    end
  end

  defp handle_undo(activity, actor) do
    object = activity["object"]

    case object_type(object) do
      "Like" -> remove_reaction(Like, object, actor)
      "Announce" -> remove_reaction(Boost, object, actor)
      "Follow" -> remove_follow(object, actor)
      _ -> :ok
    end
  end

  defp remove_reaction(resource, object, actor) do
    with {:ok, post_uri} <- object_uri(object["object"]),
         {:ok, %Post{} = post} <- Social.get_post_by_uri(post_uri),
         {:ok, %{} = reaction} <- reaction_between(resource, actor.id, post.id) do
      Ash.destroy(reaction)
    else
      _ -> :ok
    end
  end

  defp remove_follow(object, actor) do
    with {:ok, target_uri} <- object_uri(object["object"]),
         {:ok, %Actor{} = target} <- Actors.fetch_by_uri(target_uri),
         {:ok, %Follow{} = follow} <- follow_between(actor.id, target.id) do
      Ash.destroy(follow)
    else
      _ -> :ok
    end
  end

  defp insert_attachments(post, actor, attachments) do
    Enum.reduce_while(attachments, :ok, fn attachment, :ok ->
      case attachment_attrs(attachment) do
        {:ok, attrs} ->
          case Ash.create(
                 Media,
                 Map.merge(attrs, %{
                   owner_id: actor.id,
                   post_id: post.id,
                   usage: :post,
                   storage_path: nil,
                   external_url: attrs.url,
                   byte_size: 0
                 }),
                 action: :create
               ) do
            {:ok, _} -> {:cont, :ok}
            {:error, error} -> {:halt, {:error, error}}
          end

        :skip ->
          {:cont, :ok}
      end
    end)
  end

  defp attachment_attrs(attachment) when is_map(attachment) do
    url = attachment["url"]
    media_type = attachment["mediaType"] || ""
    name = Sanitize.plain_text(attachment["name"])

    kind =
      cond do
        attachment["type"] == "Image" or String.starts_with?(media_type, "image/") -> :image
        attachment["type"] == "Audio" or String.starts_with?(media_type, "audio/") -> :audio
        true -> nil
      end

    if kind && URLs.valid_http_url?(url) do
      {:ok,
       %{
         kind: kind,
         url: url,
         media_type:
           presence(media_type, if(kind == :image, do: "image/jpeg", else: "audio/mpeg")),
         alt: name,
         title: name
       }}
    else
      :skip
    end
  end

  defp attachment_attrs(_), do: :skip

  defp notify_reply(post, actor) do
    if post.reply_to_id do
      case Social.get_post(post.reply_to_id) do
        {:ok, %Post{author_id: recipient_id}} -> notify(recipient_id, actor.id, post.id, :reply)
        _ -> :ok
      end
    else
      :ok
    end
  end

  defp notify(recipient_id, actor_id, _post_id, _kind) when recipient_id == actor_id, do: :ok

  defp notify(recipient_id, actor_id, post_id, kind) do
    case Ash.create(
           Notification,
           %{recipient_id: recipient_id, actor_id: actor_id, post_id: post_id, kind: kind},
           action: :create
         ) do
      {:ok, _} -> :ok
      {:error, _} -> :ok
    end
  end

  defp follow_between(follower_id, followed_id) do
    Follow
    |> Ash.Query.for_read(:between, %{follower_id: follower_id, followed_id: followed_id})
    |> Ash.read_one(load: [:follower, :followed])
  end

  defp reaction_between(resource, actor_id, post_id) do
    resource
    |> Ash.Query.for_read(:between, %{actor_id: actor_id, post_id: post_id})
    |> Ash.read_one()
  end

  defp reply_id({:ok, uri}) do
    case Social.get_post_by_uri(uri) do
      {:ok, %Post{id: id}} -> id
      _ -> nil
    end
  end

  defp reply_id(_), do: nil

  defp visibility(object) do
    cond do
      Activity.public() in audience_uris(object["to"]) -> :public
      Activity.public() in audience_uris(object["cc"]) -> :unlisted
      true -> :followers
    end
  end

  defp audience_uris(value) do
    value
    |> List.wrap()
    |> Enum.map(fn
      uri when is_binary(uri) -> uri
      %{"id" => uri} -> uri
      _ -> nil
    end)
  end

  defp ensure_domain_allowed(actor) do
    if Moderation.domain_blocked?(actor.domain),
      do: {:error, "Remote domain is blocked."},
      else: :ok
  end

  defp actor_uri(%{"id" => id}), do: {:ok, id}
  defp actor_uri(uri) when is_binary(uri), do: {:ok, uri}
  defp actor_uri(_), do: {:error, "Activity actor is missing."}

  defp object_uri(%{"id" => id}), do: {:ok, id}
  defp object_uri(uri) when is_binary(uri), do: {:ok, uri}
  defp object_uri(_), do: {:error, "Activity object is missing."}

  defp object_type(%{"type" => type}) when is_binary(type), do: type
  defp object_type(%{"type" => [type | _]}) when is_binary(type), do: type
  defp object_type(_), do: nil

  defp fetch_string(document, key) do
    case document[key] do
      value when is_binary(value) and value != "" -> {:ok, value}
      _ -> {:error, "Activity is missing #{key}."}
    end
  end

  defp parse_datetime(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} -> datetime
      _ -> DateTime.utc_now()
    end
  end

  defp parse_datetime(_), do: DateTime.utc_now()

  defp presence("", fallback), do: fallback
  defp presence(nil, fallback), do: fallback
  defp presence(value, _), do: value

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)

  defp normalize({:ok, _}), do: :ok
  defp normalize(:ok), do: :ok
  defp normalize({:error, _} = error), do: error
  defp normalize(_), do: {:error, "Activity preconditions were not met."}
end
