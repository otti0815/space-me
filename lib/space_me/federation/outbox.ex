defmodule SpaceMe.Federation.Outbox do
  import Ash.Expr
  require Ash.Query

  alias SpaceMe.Federation.{Activity, Actors, Actor, DeliveryWorker}
  alias SpaceMe.Social.{Boost, Follow, Like, Post}
  alias SpaceMe.Social.Service, as: Social
  alias SpaceMe.URLs

  def post_created(post_id) do
    with {:ok, %Post{} = post} <- Social.get_post(post_id) do
      post
      |> Activity.create_json()
      |> deliver_to_post_audience(post)
    end
  end

  def post_deleted(post_id) do
    with {:ok, %Post{} = post} <- Social.get_post(post_id) do
      activity = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => URLs.local_post_activity_url(post.id) <> "/delete",
        "type" => "Delete",
        "actor" => URLs.actor_url(post.author),
        "to" => [Activity.public()],
        "object" => URLs.post_url(post)
      }

      deliver_to_followers(post.author, activity)
    end
  end

  def follow_requested(follow_id) do
    with {:ok, %Follow{} = follow} <- Ash.get(Follow, follow_id, load: [:follower, :followed]) do
      activity = follow_activity("Follow", follow)
      deliver(follow.follower, Actors.inbox_for(follow.followed), activity)
    end
  end

  def accept_follow(follow_id) do
    with {:ok, %Follow{} = follow} <- Ash.get(Follow, follow_id, load: [:follower, :followed]) do
      activity = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => Activity.follow_url(follow.id) <> "/accept",
        "type" => "Accept",
        "actor" => URLs.actor_url(follow.followed),
        "object" => follow_activity("Follow", follow)
      }

      deliver(follow.followed, Actors.inbox_for(follow.follower), activity)
    end
  end

  def unfollow(actor_id, target_id) do
    with {:ok, %Actor{} = actor} <- Ash.get(Actor, actor_id),
         {:ok, %Actor{} = target} <- Ash.get(Actor, target_id),
         {:ok, follow} <- follow_between(actor_id, target_id) do
      object = follow && follow_activity("Follow", follow)

      activity = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => Activity.follow_url(Ash.UUID.generate()),
        "type" => "Undo",
        "actor" => URLs.actor_url(actor),
        "object" =>
          object ||
            %{
              "type" => "Follow",
              "actor" => URLs.actor_url(actor),
              "object" => URLs.actor_url(target)
            }
      }

      deliver(actor, Actors.inbox_for(target), activity)
    end
  end

  def like_created(like_id) do
    with {:ok, %Like{} = like} <- Ash.get(Like, like_id, load: [:actor, post: [:author]]) do
      activity = reaction_activity("Like", Activity.like_url(like.id), like.actor, like.post)
      deliver_to_remote_author(like.actor, like.post, activity)
    end
  end

  def like_removed(actor_id, post_id) do
    remove_reaction(Like, actor_id, post_id, "Like", &Activity.like_url/1)
  end

  def boost_created(boost_id) do
    with {:ok, %Boost{} = boost} <- Ash.get(Boost, boost_id, load: [:actor, post: [:author]]) do
      activity =
        reaction_activity("Announce", Activity.boost_url(boost.id), boost.actor, boost.post)

      deliver_to_remote_author(boost.actor, boost.post, activity)
    end
  end

  def boost_removed(actor_id, post_id) do
    remove_reaction(Boost, actor_id, post_id, "Announce", &Activity.boost_url/1)
  end

  defp deliver_to_post_audience(activity, post) do
    :ok = deliver_to_followers(post.author, activity)

    if post.reply_to_id do
      with {:ok, %Post{} = parent} <- Social.get_post(post.reply_to_id),
           false <- parent.author.is_local do
        deliver(post.author, Actors.inbox_for(parent.author), activity)
      else
        _ -> :ok
      end
    end

    :ok
  end

  defp deliver_to_followers(actor, activity) do
    Follow
    |> Ash.Query.for_read(:read)
    |> Ash.Query.filter(expr(followed_id == ^actor.id and status == :accepted))
    |> Ash.read!(load: [:follower])
    |> Enum.map(& &1.follower)
    |> Enum.reject(& &1.is_local)
    |> Enum.map(&Actors.inbox_for/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.each(&deliver(actor, &1, activity))

    :ok
  end

  defp deliver_to_remote_author(actor, post, activity) do
    if post.author.is_local do
      :ok
    else
      deliver(actor, Actors.inbox_for(post.author), activity)
    end
  end

  defp reaction_activity(type, id, actor, post) do
    %{
      "@context" => "https://www.w3.org/ns/activitystreams",
      "id" => id,
      "type" => type,
      "actor" => URLs.actor_url(actor),
      "object" => URLs.post_url(post),
      "to" => [Activity.public()]
    }
  end

  defp remove_reaction(resource, actor_id, post_id, type, url_fun) do
    with {:ok, %Actor{} = actor} <- Ash.get(Actor, actor_id),
         {:ok, %Post{} = post} <- Social.get_post(post_id),
         {:ok, reaction} <- reaction_between(resource, actor_id, post_id) do
      object = reaction && reaction_activity(type, url_fun.(reaction.id), actor, post)

      activity = %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => url_fun.(Ash.UUID.generate()),
        "type" => "Undo",
        "actor" => URLs.actor_url(actor),
        "object" => object || reaction_activity(type, url_fun.(Ash.UUID.generate()), actor, post)
      }

      deliver_to_remote_author(actor, post, activity)
    end
  end

  defp follow_activity(type, follow) do
    %{
      "@context" => "https://www.w3.org/ns/activitystreams",
      "id" => follow.remote_activity_uri || Activity.follow_url(follow.id),
      "type" => type,
      "actor" => URLs.actor_url(follow.follower),
      "object" => URLs.actor_url(follow.followed)
    }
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

  defp deliver(_actor, nil, _activity), do: :ok

  defp deliver(actor, inbox, activity) do
    %{"actor_id" => actor.id, "inbox" => inbox, "activity" => activity}
    |> DeliveryWorker.new()
    |> Oban.insert()
  end
end
