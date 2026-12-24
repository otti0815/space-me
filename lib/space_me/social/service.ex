defmodule SpaceMe.Social.Service do
  import Ash.Expr
  require Ash.Query

  alias SpaceMe.Federation.Actor
  alias SpaceMe.Moderation.Service, as: Moderation

  alias SpaceMe.Social.{
    Boost,
    Follow,
    GuestbookEntry,
    Like,
    Media,
    Notification,
    Post,
    TopFriend
  }

  alias SpaceMe.{MediaStore, Repo}

  def local_actor(username) do
    Actor
    |> Ash.Query.for_read(:local_by_username, %{username: username})
    |> Ash.read_one()
  end

  def get_post(id) do
    Ash.get(Post, id, load: [:author, :media, :likes, :boosts, :reply_to])
  end

  def get_post_by_uri(uri) do
    local_prefix = SpaceMe.URLs.base_url() <> "/ap/posts/"

    if String.starts_with?(uri, local_prefix) do
      id = uri |> String.replace_prefix(local_prefix, "") |> String.split("/") |> hd()
      get_post(id)
    else
      Post
      |> Ash.Query.for_read(:by_remote_uri, %{remote_uri: uri})
      |> Ash.read_one(load: [:author, :media, :likes, :boosts, :reply_to])
    end
  end

  def present_post(post, viewer) do
    [post]
    |> present_posts(viewer)
    |> List.first()
  end

  def public_posts(actor) do
    Post
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(
      expr(author_id == ^actor.id and visibility == :public and is_nil(deleted_at))
    )
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(20)
    |> Ash.read!(load: [:author, :media, :likes, :boosts, :reply_to])
  end

  def public_post_count(actor) do
    Post
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(
      expr(author_id == ^actor.id and visibility == :public and is_nil(deleted_at))
    )
    |> Ash.count!()
  end

  def followers(actor) do
    Follow
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(expr(followed_id == ^actor.id and status == :accepted))
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(200)
    |> Ash.read!(load: [:follower])
  end

  def timeline(viewer, :home) do
    actor_ids = [viewer.id | following_ids(viewer)]
    boosted_ids = boosted_post_ids(actor_ids)

    Post
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(
      expr(is_nil(deleted_at) and (author_id in ^actor_ids or id in ^boosted_ids))
    )
    |> recent_posts()
    |> present_posts(viewer)
  end

  def timeline(viewer, :local) do
    actor_ids = local_actor_ids()

    Post
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(
      expr(is_nil(deleted_at) and author_id in ^actor_ids and visibility == :public)
    )
    |> recent_posts()
    |> present_posts(viewer)
  end

  def timeline(viewer, {:profile, profile}) do
    query =
      Post
      |> Ash.Query.for_read(:read)
      |> Ash.Query.filter(expr(is_nil(deleted_at) and author_id == ^profile.id))

    query =
      if viewer && (viewer.id == profile.id or following?(viewer, profile)) do
        query
      else
        Ash.Query.filter(query, expr(visibility in [:public, :unlisted]))
      end

    query
    |> recent_posts()
    |> present_posts(viewer)
  end

  def create_post(actor, params, uploads \\ []) do
    content = params |> Map.get("content", "") |> String.trim()
    warning = params |> Map.get("content_warning", "") |> String.trim()
    reply_to_id = presence(Map.get(params, "reply_to_id"))

    with {:ok, visibility} <- parse_visibility(Map.get(params, "visibility", "public")),
         :ok <- validate_content(content),
         {:ok, reply} <- fetch_reply(reply_to_id, actor),
         {:ok, result} <- insert_post(actor, content, warning, visibility, reply, uploads) do
      SpaceMe.Federation.Outbox.post_created(result.id)
      {:ok, result}
    end
  end

  def delete_post(actor, post_id) do
    with {:ok, %Post{author_id: author_id} = post} <- get_post(post_id),
         :ok <- authorize_author(actor, author_id) do
      SpaceMe.Federation.Outbox.post_deleted(post.id)
      Ash.update(post, %{deleted_at: now()}, action: :update)
    end
  end

  def toggle_like(actor, post_id) do
    toggle_reaction(Like, actor, post_id, :like)
  end

  def toggle_boost(actor, post_id) do
    toggle_reaction(Boost, actor, post_id, :boost)
  end

  def follow(actor, target) do
    cond do
      actor.id == target.id ->
        {:error, "You cannot follow yourself."}

      Moderation.blocked?(actor, target.id) ->
        {:error, "Follow is blocked."}

      true ->
        case reaction_between(Follow, :between, actor.id, target.id, :follower_id, :followed_id) do
          {:ok, nil} -> insert_follow(actor, target)
          {:ok, follow} -> {:ok, follow}
          {:error, error} -> {:error, error}
        end
    end
  end

  def unfollow(actor, target) do
    case reaction_between(Follow, :between, actor.id, target.id, :follower_id, :followed_id) do
      {:ok, nil} ->
        {:ok, nil}

      {:ok, follow} ->
        SpaceMe.Federation.Outbox.unfollow(actor.id, target.id)
        Ash.destroy(follow)

      {:error, error} ->
        {:error, error}
    end
  end

  def following?(nil, _target), do: false

  def following?(actor, target) do
    case reaction_between(Follow, :between, actor.id, target.id, :follower_id, :followed_id) do
      {:ok, %Follow{status: :accepted}} -> true
      _ -> false
    end
  end

  def add_guestbook_entry(actor, profile, body) do
    body = String.trim(body)

    cond do
      Moderation.blocked?(actor, profile.id) ->
        {:error, "Guestbook entries are blocked."}

      body == "" ->
        {:error, "Guestbook entries cannot be empty."}

      true ->
        with {:ok, entry} <-
               Ash.create(
                 GuestbookEntry,
                 %{profile_id: profile.id, author_id: actor.id, body: body},
                 action: :create
               ) do
          notify(profile.id, actor.id, nil, :guestbook)
          {:ok, entry}
        end
    end
  end

  def guestbook_entries(profile) do
    GuestbookEntry
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(expr(profile_id == ^profile.id))
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(100)
    |> Ash.read!(load: [:author])
  end

  def top_friends(profile) do
    TopFriend
    |> Ash.Query.for_read(:for_owner, %{owner_id: profile.id})
    |> Ash.Query.sort(position: :asc)
    |> Ash.read!(load: [:friend])
  end

  def update_top_friends(actor, usernames) do
    usernames = usernames |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == "")) |> Enum.uniq()

    if length(usernames) > 8 do
      {:error, "Top friends is limited to eight profiles."}
    else
      with {:ok, friends} <- resolve_local_actors(usernames),
           {:ok, result} <- replace_top_friends(actor, friends) do
        {:ok, result}
      end
    end
  end

  def notifications(actor) do
    Notification
    |> Ash.Query.for_read(:for_recipient, %{recipient_id: actor.id})
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(50)
    |> Ash.read!(load: [:actor, :post])
  end

  def mark_notifications_read(actor) do
    actor
    |> notifications()
    |> Enum.filter(&is_nil(&1.read_at))
    |> Enum.each(&Ash.update!(&1, %{read_at: now()}, action: :update))

    :ok
  end

  def counts(actor) do
    %{
      posts:
        Ash.count!(
          Post
          |> Ash.Query.for_read(:read)
          |> Ash.Query.filter(expr(author_id == ^actor.id and is_nil(deleted_at)))
        ),
      followers:
        Ash.count!(
          Follow
          |> Ash.Query.for_read(:read)
          |> Ash.Query.filter(expr(followed_id == ^actor.id and status == :accepted))
        ),
      following:
        Ash.count!(
          Follow
          |> Ash.Query.for_read(:read)
          |> Ash.Query.filter(expr(follower_id == ^actor.id and status == :accepted))
        )
    }
  end

  def can_view_post?(nil, %Post{visibility: visibility, deleted_at: nil}),
    do: visibility in [:public, :unlisted]

  def can_view_post?(nil, %Post{}), do: false

  def can_view_post?(viewer, %Post{author_id: author_id, visibility: visibility} = post) do
    cond do
      not is_nil(post.deleted_at) -> false
      Moderation.blocked?(viewer, author_id) -> false
      viewer.id == author_id -> true
      visibility in [:public, :unlisted] -> true
      visibility == :followers -> following?(viewer, %Actor{id: author_id})
      true -> false
    end
  end

  defp recent_posts(query) do
    query
    |> Ash.Query.sort(inserted_at: :desc)
    |> Ash.Query.limit(50)
    |> Ash.read!(load: [:author, :media, :likes, :boosts, :reply_to])
  end

  defp present_posts(posts, viewer) do
    posts
    |> Enum.reject(fn post -> Moderation.hidden?(viewer, post.author_id) end)
    |> Enum.map(fn post ->
      %{
        post: post,
        like_count: length(post.likes),
        boost_count: length(post.boosts),
        liked: viewer && Enum.any?(post.likes, &(&1.actor_id == viewer.id)),
        boosted: viewer && Enum.any?(post.boosts, &(&1.actor_id == viewer.id))
      }
    end)
  end

  defp following_ids(actor) do
    Follow
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(expr(follower_id == ^actor.id and status == :accepted))
    |> Ash.Query.select([:followed_id])
    |> Ash.read!()
    |> Enum.map(& &1.followed_id)
  end

  defp local_actor_ids do
    Actor
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(expr(is_local == true and is_nil(deleted_at)))
    |> Ash.Query.select([:id])
    |> Ash.read!()
    |> Enum.map(& &1.id)
  end

  defp boosted_post_ids(actor_ids) do
    Boost
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(expr(actor_id in ^actor_ids))
    |> Ash.Query.select([:post_id])
    |> Ash.read!()
    |> Enum.map(& &1.post_id)
  end

  defp validate_content(""), do: {:error, "Write something before posting."}

  defp validate_content(content) when byte_size(content) > 20_000,
    do: {:error, "Post is too long."}

  defp validate_content(_), do: :ok

  defp parse_visibility(value) when value in ["public", :public], do: {:ok, :public}
  defp parse_visibility(value) when value in ["unlisted", :unlisted], do: {:ok, :unlisted}
  defp parse_visibility(value) when value in ["followers", :followers], do: {:ok, :followers}
  defp parse_visibility(_), do: {:error, "Invalid post visibility."}

  defp fetch_reply(nil, _actor), do: {:ok, nil}

  defp fetch_reply(id, actor) do
    case get_post(id) do
      {:ok, %Post{} = post} ->
        if can_view_post?(actor, post),
          do: {:ok, post},
          else: {:error, "The post you are replying to is not available."}

      {:ok, nil} ->
        {:error, "The post you are replying to no longer exists."}

      {:error, _} ->
        {:error, "The post you are replying to no longer exists."}
    end
  end

  defp insert_post(actor, content, warning, visibility, reply, uploads) do
    Repo.transaction(fn ->
      with {:ok, post} <-
             Ash.create(
               Post,
               %{
                 author_id: actor.id,
                 reply_to_id: reply && reply.id,
                 content: content,
                 content_warning: warning,
                 visibility: visibility,
                 remote_uri: nil,
                 published_at: DateTime.utc_now()
               },
               action: :create
             ),
           :ok <- insert_uploads(actor, post, uploads) do
        if reply && reply.author_id != actor.id,
          do: notify(reply.author_id, actor.id, post.id, :reply)

        post
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  defp insert_uploads(_actor, _post, []), do: :ok

  defp insert_uploads(actor, post, uploads) do
    Enum.reduce_while(uploads, :ok, fn item, :ok ->
      upload = Map.fetch!(item, :upload)
      alt = Map.get(item, :alt, "")

      with {:ok, kind} <- MediaStore.kind_for_upload(upload),
           {:ok, stored} <- MediaStore.store(upload, kind),
           {:ok, _media} <-
             Ash.create(
               Media,
               Map.merge(stored, %{
                 owner_id: actor.id,
                 post_id: post.id,
                 kind: kind,
                 usage: :post,
                 alt: alt,
                 title: "",
                 url: nil,
                 external_url: nil
               }),
               action: :create
             ) do
        {:cont, :ok}
      else
        {:error, reason} -> {:halt, Repo.rollback(reason)}
      end
    end)
  end

  defp toggle_reaction(resource, actor, post_id, kind) do
    with {:ok, %Post{} = post} <- get_post(post_id),
         true <- can_view_post?(actor, post) || {:error, "This post is not available."},
         {:ok, existing} <-
           reaction_between(resource, :between, actor.id, post.id, :actor_id, :post_id) do
      case existing do
        nil -> insert_reaction(resource, actor, post, kind)
        reaction -> remove_reaction(resource, reaction, actor, post, kind)
      end
    end
  end

  defp insert_reaction(resource, actor, post, kind) do
    with {:ok, reaction} <-
           Ash.create(resource, %{actor_id: actor.id, post_id: post.id, remote_activity_uri: nil},
             action: :create
           ) do
      notify(post.author_id, actor.id, post.id, kind)

      case kind do
        :like -> SpaceMe.Federation.Outbox.like_created(reaction.id)
        :boost -> SpaceMe.Federation.Outbox.boost_created(reaction.id)
      end

      {:ok, reaction}
    end
  end

  defp remove_reaction(_resource, reaction, actor, post, kind) do
    case kind do
      :like -> SpaceMe.Federation.Outbox.like_removed(actor.id, post.id)
      :boost -> SpaceMe.Federation.Outbox.boost_removed(actor.id, post.id)
    end

    Ash.destroy(reaction)
  end

  defp insert_follow(actor, target) do
    status = if target.is_local, do: :accepted, else: :pending

    with {:ok, follow} <-
           Ash.create(
             Follow,
             %{
               follower_id: actor.id,
               followed_id: target.id,
               status: status,
               remote_activity_uri: nil
             },
             action: :create
           ) do
      if target.is_local do
        notify(target.id, actor.id, nil, :follow)
      else
        SpaceMe.Federation.Outbox.follow_requested(follow.id)
      end

      {:ok, follow}
    end
  end

  defp reaction_between(resource, action, left_id, right_id, left_field, right_field) do
    args = [{left_field, left_id}, {right_field, right_id}] |> Map.new()

    resource
    |> Ash.Query.for_read(action, args)
    |> Ash.read_one()
  end

  defp resolve_local_actors(usernames) do
    Enum.reduce_while(usernames, {:ok, []}, fn username, {:ok, acc} ->
      case local_actor(username) do
        {:ok, %Actor{} = actor} -> {:cont, {:ok, [actor | acc]}}
        _ -> {:halt, {:error, "Unknown local profile: #{username}"}}
      end
    end)
    |> then(fn
      {:ok, actors} -> {:ok, Enum.reverse(actors)}
      error -> error
    end)
  end

  defp replace_top_friends(actor, friends) do
    Repo.transaction(fn ->
      existing =
        TopFriend
        |> Ash.Query.for_read(:for_owner, %{owner_id: actor.id})
        |> Ash.read!()

      Enum.each(existing, &Ash.destroy!/1)

      friends
      |> Enum.with_index(1)
      |> Enum.each(fn {friend, position} ->
        Ash.create!(
          TopFriend,
          %{owner_id: actor.id, friend_id: friend.id, position: position},
          action: :create
        )
      end)

      top_friends(actor)
    end)
  end

  defp notify(recipient_id, actor_id, _post_id, _kind) when recipient_id == actor_id, do: :ok

  defp notify(recipient_id, actor_id, post_id, kind) do
    Notification
    |> Ash.create(
      %{recipient_id: recipient_id, actor_id: actor_id, post_id: post_id, kind: kind},
      action: :create
    )
    |> case do
      {:ok, _} -> :ok
      {:error, _} -> :ok
    end
  end

  defp authorize_author(actor, author_id) when actor.id == author_id, do: :ok
  defp authorize_author(_, _), do: {:error, "You can only delete your own posts."}

  defp presence(""), do: nil
  defp presence(nil), do: nil
  defp presence(value), do: value

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)
end
