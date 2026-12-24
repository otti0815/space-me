defmodule SpaceMeWeb.ActivityPubController do
  use SpaceMeWeb, :controller

  alias SpaceMe.Federation.{Activity, Actor, HttpSignatures, InboxWorker}
  alias SpaceMe.Social.{Boost, Follow, Like}
  alias SpaceMe.Social.Service, as: Social
  alias SpaceMe.{RateLimit, URLs}
  alias SpaceMeWeb.ControllerHelpers, as: Helpers

  def webfinger(conn, params) do
    with {:ok, username} <- account_username(Map.get(params, "resource", "")),
         {:ok, %Actor{} = actor} <- Social.local_actor(username) do
      conn
      |> put_resp_content_type("application/jrd+json")
      |> send_resp(
        200,
        Jason.encode!(%{
          subject: "acct:#{actor.username}@#{URLs.local_domain()}",
          links: [
            %{
              rel: "self",
              type: "application/activity+json",
              href: URLs.actor_url(actor)
            },
            %{
              rel: "self",
              type: "text/html",
              href: URLs.profile_url(actor)
            }
          ]
        })
      )
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def actor(conn, %{"username" => username}) do
    case Social.local_actor(username) do
      {:ok, %Actor{} = actor} -> activity_json(conn, Activity.actor_json(actor))
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def outbox(conn, %{"username" => username}) do
    with {:ok, %Actor{} = actor} <- Social.local_actor(username) do
      activity_json(conn, %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => URLs.actor_url(actor) <> "/outbox",
        "type" => "OrderedCollection",
        "totalItems" => Social.public_post_count(actor),
        "first" => URLs.actor_url(actor) <> "/outbox/page"
      })
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def outbox_page(conn, %{"username" => username}) do
    with {:ok, %Actor{} = actor} <- Social.local_actor(username) do
      posts = Social.public_posts(actor)

      activity_json(conn, %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => URLs.actor_url(actor) <> "/outbox/page",
        "type" => "OrderedCollectionPage",
        "partOf" => URLs.actor_url(actor) <> "/outbox",
        "orderedItems" => Enum.map(posts, &Activity.create_json/1)
      })
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def followers(conn, %{"username" => username}) do
    with {:ok, %Actor{} = actor} <- Social.local_actor(username) do
      followers = Social.followers(actor)

      activity_json(conn, %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => URLs.actor_url(actor) <> "/followers",
        "type" => "OrderedCollection",
        "totalItems" => Social.counts(actor).followers,
        "orderedItems" => Enum.map(followers, &URLs.actor_url(&1.follower))
      })
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def post(conn, %{"id" => id}) do
    with {:ok, %SpaceMe.Social.Post{} = post} <- Social.get_post(id),
         true <- public_object?(post) do
      activity_json(conn, Activity.note_json(post))
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def post_activity(conn, %{"id" => id}) do
    with {:ok, %SpaceMe.Social.Post{} = post} <- Social.get_post(id),
         true <- public_object?(post) do
      activity_json(conn, Activity.create_json(post))
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def follow(conn, %{"id" => id}) do
    with {:ok, %Follow{} = follow} <- Ash.get(Follow, id, load: [:follower, :followed]),
         true <- follow.follower.is_local do
      activity_json(conn, %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => follow.remote_activity_uri || Activity.follow_url(follow.id),
        "type" => "Follow",
        "actor" => URLs.actor_url(follow.follower),
        "object" => URLs.actor_url(follow.followed)
      })
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  def like(conn, %{"id" => id}) do
    reaction(conn, Like, id, "Like", &Activity.like_url/1)
  end

  def boost(conn, %{"id" => id}) do
    reaction(conn, Boost, id, "Announce", &Activity.boost_url/1)
  end

  def inbox(conn, _params) do
    body = conn.private[:activitypub_raw_body] || ""

    case Jason.decode(body) do
      {:ok, activity} when is_map(activity) ->
        if RateLimit.allowed?("inbox:" <> Helpers.remote_ip(conn), 120, 60_000) do
          case HttpSignatures.verify_request(conn, body) do
            {:ok, _actor} ->
              case Oban.insert(InboxWorker.new(%{"activity" => activity})) do
                {:ok, _job} -> activity_json(conn, %{"status" => "accepted"}, 202)
                {:error, _} -> activity_json(conn, %{"error" => "Could not queue activity."}, 500)
              end

            {:error, _} ->
              activity_json(conn, %{"error" => "Invalid HTTP signature."}, 401)
          end
        else
          activity_json(conn, %{"error" => "Rate limit exceeded."}, 429)
        end

      _ ->
        activity_json(conn, %{"error" => "Invalid JSON activity."}, 400)
    end
  end

  defp reaction(conn, resource, id, type, url_fun) do
    with {:ok, %{actor: actor, post: post} = reaction} <-
           Ash.get(resource, id, load: [:actor, :post]),
         true <- actor.is_local do
      activity_json(conn, %{
        "@context" => "https://www.w3.org/ns/activitystreams",
        "id" => reaction.remote_activity_uri || url_fun.(reaction.id),
        "type" => type,
        "actor" => URLs.actor_url(actor),
        "object" => URLs.post_url(post)
      })
    else
      _ -> send_resp(conn, 404, "Not Found")
    end
  end

  defp public_object?(%SpaceMe.Social.Post{
         author: %{is_local: true},
         visibility: visibility,
         deleted_at: nil
       })
       when visibility in [:public, :unlisted],
       do: true

  defp public_object?(_), do: false

  defp account_username("acct:" <> account) do
    case String.split(account, "@", parts: 2) do
      [username, host] ->
        if String.downcase(host) == String.downcase(URLs.local_domain()),
          do: {:ok, username},
          else: {:error, :wrong_host}

      _ ->
        {:error, :invalid_account}
    end
  end

  defp account_username(_), do: {:error, :invalid_account}

  defp activity_json(conn, document, status \\ 200) do
    conn
    |> put_resp_content_type("application/activity+json")
    |> send_resp(status, Jason.encode!(document))
  end
end
