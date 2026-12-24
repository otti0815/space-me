defmodule SpaceMe.SocialAuthorizationTest do
  use SpaceMe.DataCase

  alias SpaceMe.Factory
  alias SpaceMe.Moderation.Service, as: Moderation
  alias SpaceMe.Social.Service, as: Social

  setup do
    {:ok, author: Factory.register_user("author"), other: Factory.register_user("other")}
  end

  test "blocked actors cannot view or react to each other's posts", %{
    author: author,
    other: other
  } do
    post = Factory.create_post(author.actor)
    assert :ok = Moderation.block(other.actor, author.actor)

    refute Social.can_view_post?(other.actor, post)
    assert {:error, _} = Social.toggle_like(other.actor, post.id)
    assert {:error, _} = Social.toggle_boost(other.actor, post.id)
  end

  test "users cannot reply to posts they cannot view", %{author: author, other: other} do
    {:ok, post} =
      Social.create_post(author.actor, %{
        "content" => "Followers only",
        "content_warning" => "",
        "visibility" => "followers"
      })

    assert {:error, _} =
             Social.create_post(other.actor, %{
               "content" => "Unauthorized reply",
               "content_warning" => "",
               "visibility" => "public",
               "reply_to_id" => post.id
             })
  end
end
