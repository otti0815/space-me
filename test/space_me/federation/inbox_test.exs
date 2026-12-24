defmodule SpaceMe.Federation.InboxTest do
  use SpaceMe.DataCase

  alias SpaceMe.Factory
  alias SpaceMe.Federation.{Activity, Inbox, InboxWorker}
  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMe.Social.{Follow, Like, Post}
  alias SpaceMe.Social.Service, as: Social
  alias SpaceMe.URLs

  test "remote creates are sanitized, stored with media, and deduplicated" do
    remote = Factory.remote_actor()
    object_uri = "https://remote.test/posts/1"

    activity = %{
      "id" => "https://remote.test/activities/create-1",
      "type" => "Create",
      "actor" => remote.uri,
      "object" => %{
        "id" => object_uri,
        "type" => "Note",
        "attributedTo" => remote.uri,
        "content" => "<p>Hello <script>alert(1)</script></p>",
        "published" => "2026-01-02T03:04:05Z",
        "to" => [Activity.public()],
        "attachment" => [
          %{
            "type" => "Image",
            "mediaType" => "image/png",
            "url" => "https://remote.test/image.png",
            "name" => "pixel"
          }
        ]
      }
    }

    job = %Oban.Job{args: %{"activity" => activity}}
    assert :ok = InboxWorker.perform(job)
    assert :ok = InboxWorker.perform(job)

    assert {:ok, %Post{} = post} = Social.get_post_by_uri(object_uri)
    assert post.content =~ "Hello"
    refute post.content =~ "<script>"
    assert length(post.media) == 1
    assert Ash.count!(Post) == 1
  end

  test "remote follows are accepted and local follow requests accept remotely" do
    local = Factory.register_user("local")
    remote = Factory.remote_actor()

    follow_activity = %{
      "id" => "https://remote.test/activities/follow-1",
      "type" => "Follow",
      "actor" => remote.uri,
      "object" => URLs.actor_url(local.actor)
    }

    assert :ok = Inbox.process(follow_activity)

    assert {:ok, %Follow{status: :accepted}} =
             Follow
             |> Ash.Query.for_read(:between, %{
               follower_id: remote.id,
               followed_id: local.actor.id
             })
             |> Ash.read_one()

    assert {:ok, %Follow{status: :pending} = follow} = Social.follow(local.actor, remote)

    accept_activity = %{
      "id" => "https://remote.test/activities/accept-1",
      "type" => "Accept",
      "actor" => remote.uri,
      "object" => %{
        "type" => "Follow",
        "actor" => URLs.actor_url(local.actor),
        "object" => remote.uri
      }
    }

    assert :ok = Inbox.process(accept_activity)
    assert Ash.get!(Follow, follow.id).status == :accepted
  end

  test "remote likes can be undone" do
    local = Factory.register_user("local")
    remote = Factory.remote_actor()
    post = Factory.create_post(local.actor)

    like_activity = %{
      "id" => "https://remote.test/activities/like-1",
      "type" => "Like",
      "actor" => remote.uri,
      "object" => URLs.post_url(post)
    }

    assert :ok = Inbox.process(like_activity)
    assert Ash.count!(Like) == 1

    undo_activity = %{
      "id" => "https://remote.test/activities/undo-1",
      "type" => "Undo",
      "actor" => remote.uri,
      "object" => %{"type" => "Like", "object" => URLs.post_url(post)}
    }

    assert :ok = Inbox.process(undo_activity)
    assert Ash.count!(Like) == 0
  end

  test "domain blocks reject remote activities" do
    local = Factory.register_user("local")
    remote = Factory.remote_actor()

    assert {:ok, _} =
             Moderation.add_domain_block(%{"domain" => "remote.test", "reason" => "test"})

    activity = %{
      "id" => "https://remote.test/activities/blocked-1",
      "type" => "Follow",
      "actor" => remote.uri,
      "object" => URLs.actor_url(local.actor)
    }

    assert {:error, _} = Inbox.process(activity)
  end
end
