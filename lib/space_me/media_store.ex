defmodule SpaceMe.MediaStore do
  import Bitwise

  @max_image_bytes 8 * 1024 * 1024
  @max_audio_bytes 20 * 1024 * 1024

  def store(%Plug.Upload{path: path}, kind) when kind in [:image, :audio] do
    with {:ok, size} <- file_size(path, kind),
         {:ok, header} <- read_header(path),
         {:ok, extension, media_type} <- detect(kind, header) do
      relative = Path.join([date_prefix(), Ash.UUID.generate() <> extension])
      destination = Path.join(root(), relative)
      File.mkdir_p!(Path.dirname(destination))
      File.cp!(path, destination)
      {:ok, %{storage_path: destination, media_type: media_type, byte_size: size}}
    end
  end

  def store(_, _), do: {:error, "Unsupported upload."}

  def root do
    Application.get_env(:space_me, :media_path) || Path.expand("../../media", __DIR__)
  end

  def kind_for_upload(%Plug.Upload{content_type: content_type}) when is_binary(content_type) do
    cond do
      String.starts_with?(content_type, "image/") -> {:ok, :image}
      String.starts_with?(content_type, "audio/") -> {:ok, :audio}
      true -> {:error, "Only image and audio uploads are allowed."}
    end
  end

  def kind_for_upload(_), do: {:error, "Only image and audio uploads are allowed."}

  defp file_size(path, kind) do
    case File.stat(path) do
      {:ok, %{size: 0}} -> {:error, "The uploaded file is empty."}
      {:ok, %{size: size}} when kind == :image and size <= @max_image_bytes -> {:ok, size}
      {:ok, %{size: size}} when kind == :audio and size <= @max_audio_bytes -> {:ok, size}
      {:ok, _} -> {:error, "The uploaded file is too large."}
      {:error, _} -> {:error, "The uploaded file could not be read."}
    end
  end

  defp read_header(path) do
    case File.open(path, [:read, :binary]) do
      {:ok, device} ->
        result = IO.binread(device, 32)
        File.close(device)
        {:ok, result}

      {:error, _} ->
        {:error, "The uploaded file could not be read."}
    end
  end

  defp detect(:image, header) do
    cond do
      String.starts_with?(header, <<0x89, "PNG\r\n\x1A\n">>) ->
        {:ok, ".png", "image/png"}

      String.starts_with?(header, <<0xFF, 0xD8, 0xFF>>) ->
        {:ok, ".jpg", "image/jpeg"}

      String.starts_with?(header, "GIF87a") ->
        {:ok, ".gif", "image/gif"}

      String.starts_with?(header, "GIF89a") ->
        {:ok, ".gif", "image/gif"}

      match?(<<"RIFF", _::binary-size(4), "WEBP", _::binary>>, header) ->
        {:ok, ".webp", "image/webp"}

      true ->
        {:error, "The image must be a valid PNG, JPEG, GIF, or WebP file."}
    end
  end

  defp detect(:audio, header) do
    cond do
      String.starts_with?(header, "OggS") ->
        {:ok, ".ogg", "audio/ogg"}

      String.starts_with?(header, "fLaC") ->
        {:ok, ".flac", "audio/flac"}

      String.starts_with?(header, "ID3") ->
        {:ok, ".mp3", "audio/mpeg"}

      match?(<<"RIFF", _::binary-size(4), "WAVE", _::binary>>, header) ->
        {:ok, ".wav", "audio/wav"}

      match?(<<_::binary-size(4), "ftyp", _::binary>>, header) ->
        {:ok, ".m4a", "audio/mp4"}

      match?(<<0xFF, second, _::binary>> when band(second, 0xE0) == 0xE0, header) ->
        {:ok, ".mp3", "audio/mpeg"}

      true ->
        {:error, "The audio must be a valid MP3, Ogg, FLAC, WAV, or M4A file."}
    end
  end

  defp date_prefix do
    date = Date.utc_today()

    Path.join([
      Integer.to_string(date.year),
      String.pad_leading(Integer.to_string(date.month), 2, "0")
    ])
  end
end
