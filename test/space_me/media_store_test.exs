defmodule SpaceMe.MediaStoreTest do
  use SpaceMe.DataCase

  import Ash.Expr
  require Ash.Query

  alias SpaceMe.{Factory, MediaStore}
  alias SpaceMe.Social.{Media, ProfileService}

  setup do
    root = MediaStore.root()
    File.mkdir_p!(root)
    on_exit(fn -> File.rm_rf!(root) end)
    :ok
  end

  test "validates image and audio signatures" do
    png = upload(<<0x89, "PNG\r\n\x1A\n", 0, 0, 0, 0>>, "image/png", "pixel.png")
    assert {:ok, %{media_type: "image/png", storage_path: path}} = MediaStore.store(png, :image)
    assert File.exists?(path)

    ogg = upload("OggS" <> :binary.copy(<<0>>, 20), "audio/ogg", "track.ogg")
    assert {:ok, %{media_type: "audio/ogg"}} = MediaStore.store(ogg, :audio)

    invalid = upload("not an image", "image/png", "fake.png")
    assert {:error, _} = MediaStore.store(invalid, :image)
  end

  test "profile music uploads update the actor and media library" do
    account = Factory.register_user("music")
    ogg = upload("OggS" <> :binary.copy(<<0>>, 20), "audio/ogg", "track.ogg")

    assert {:ok, updated} =
             ProfileService.update(
               account.actor,
               %{"profile_song_title" => "Test track"},
               %{"profile_track" => ogg}
             )

    assert updated.profile_song_url =~ "/media/"
    assert updated.profile_song_title == "Test track"

    assert Ash.count!(
             Media
             |> Ash.Query.for_read(:read)
             |> Ash.Query.filter(expr(usage == :profile_track and owner_id == ^updated.id))
           ) == 1
  end

  test "unrelated profile edits preserve existing music links" do
    account = Factory.register_user("musiclinks")

    assert {:ok, _} =
             ProfileService.update(account.actor, %{
               "profile_song_title" => "Existing track",
               "profile_song_url" => "https://cdn.example/track.ogg",
               "profile_song_external_url" => "https://music.example/track"
             })

    actor = Ash.get!(SpaceMe.Federation.Actor, account.actor.id)
    assert {:ok, updated} = ProfileService.update(actor, %{"display_name" => "Renamed"})
    assert updated.profile_song_title == "Existing track"
    assert updated.profile_song_url == "https://cdn.example/track.ogg"
    assert updated.profile_song_external_url == "https://music.example/track"
  end

  defp upload(contents, content_type, filename) do
    path =
      Path.join(MediaStore.root(), "source-#{System.unique_integer([:positive])}-#{filename}")

    File.write!(path, contents)
    %Plug.Upload{path: path, content_type: content_type, filename: filename}
  end
end
