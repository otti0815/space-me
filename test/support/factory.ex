defmodule SpaceMe.Factory do
  alias SpaceMe.Accounts.Service, as: Accounts
  alias SpaceMe.Federation.Actor
  alias SpaceMe.{KeyPair, Social}

  def register_user(prefix \\ "user") do
    unique = System.unique_integer([:positive])

    username =
      "#{prefix}#{unique}"
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9_]/, "")
      |> String.slice(0, 32)

    email = "#{username}@example.com"
    password = "correct-horse-battery"

    {:ok, result} =
      Accounts.register(%{
        "email" => email,
        "username" => username,
        "password" => password,
        "password_confirmation" => password
      })

    Map.merge(result, %{email: email, password: password})
  end

  def remote_actor(prefix \\ "remote") do
    unique = System.unique_integer([:positive])
    username = "#{prefix}#{unique}"
    keys = KeyPair.generate()

    {:ok, actor} =
      Ash.create(
        Actor,
        Map.merge(keys, %{
          uri: "https://remote.test/users/#{username}",
          username: username,
          domain: "remote.test",
          display_name: "Remote User",
          bio: "",
          inbox_url: "https://remote.test/inbox",
          shared_inbox_url: nil,
          private_key_pem: nil,
          is_local: false,
          user_id: nil,
          avatar_url: nil,
          banner_url: nil,
          profile_song_url: nil,
          profile_song_title: "",
          profile_song_external_url: nil,
          accent_color: "#ff4fd8",
          background_color: "#10152f",
          text_color: "#f7f5ff",
          font_family: :system,
          layout: :cosmic
        }),
        action: :create
      )

    actor
  end

  def login(conn, account) do
    Plug.Test.init_test_session(conn, %{user_id: account.user.id})
  end

  def create_post(actor, content \\ "Hello from the test suite") do
    {:ok, post} =
      Social.Service.create_post(actor, %{
        "content" => content,
        "content_warning" => "",
        "visibility" => "public"
      })

    post
  end

  def registration_params(username) do
    %{
      "email" => "#{username}@example.com",
      "username" => username,
      "password" => "correct-horse-battery",
      "password_confirmation" => "correct-horse-battery"
    }
  end
end
