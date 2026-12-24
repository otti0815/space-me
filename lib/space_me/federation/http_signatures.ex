defmodule SpaceMe.Federation.HttpSignatures do
  alias SpaceMe.Federation.Actors
  alias SpaceMe.{KeyPair, URLs}

  def sign_request(actor, method, url, body) do
    uri = URI.parse(url)
    host = host_header(uri)
    date = :httpd_util.rfc1123_date(:calendar.universal_time()) |> to_string()
    digest = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, body))
    content_type = "application/activity+json"
    method = method |> to_string() |> String.downcase()

    signing_string =
      "(request-target): #{method} #{request_target(uri)}\n" <>
        "host: #{host}\n" <>
        "date: #{date}\n" <>
        "digest: #{digest}\n" <>
        "content-type: #{content_type}"

    signature =
      actor.private_key_pem |> then(&KeyPair.sign(signing_string, &1)) |> Base.encode64()

    key_id = URLs.actor_url(actor) <> "#main-key"

    signature_header =
      ~s{keyId="#{key_id}",algorithm="rsa-sha256",headers="(request-target) host date digest content-type",signature="#{signature}"}

    [
      {"host", host},
      {"date", date},
      {"digest", digest},
      {"content-type", content_type},
      {"signature", signature_header}
    ]
  end

  def verify_request(conn, raw_body) do
    with {:ok, params} <- signature_params(conn),
         {:ok, actor} <- actor_for_key(params["keyId"]),
         :ok <- verify_date(conn),
         :ok <- verify_digest(conn, raw_body, params),
         {:ok, signing_string} <- verification_string(conn, params),
         {:ok, signature} <- decode_signature(params["signature"]) do
      if KeyPair.verify(signing_string, signature, actor.public_key_pem) do
        {:ok, actor}
      else
        {:error, "Invalid HTTP signature."}
      end
    end
  end

  defp signature_params(conn) do
    with [header] <- Plug.Conn.get_req_header(conn, "signature"),
         captures <- Regex.scan(~r/([a-zA-Z]+)="([^"]*)"/, header),
         params <- Map.new(captures, fn [_, key, value] -> {key, value} end),
         true <-
           params["algorithm"] == "rsa-sha256" || {:error, "Unsupported signature algorithm."},
         true <- is_binary(params["keyId"]) || {:error, "Missing signature keyId."},
         true <- is_binary(params["headers"]) || {:error, "Missing signed headers."},
         true <- is_binary(params["signature"]) || {:error, "Missing signature."} do
      {:ok, params}
    else
      _ -> {:error, "Missing or invalid Signature header."}
    end
  end

  defp actor_for_key(key_id) do
    uri = URI.parse(key_id)

    if URLs.valid_http_url?(key_id) do
      actor_uri = uri |> Map.put(:fragment, nil) |> URI.to_string()
      Actors.fetch_by_uri(actor_uri, refresh: true)
    else
      {:error, "Invalid signature keyId."}
    end
  rescue
    _ -> {:error, "Invalid signature keyId."}
  end

  defp verify_date(conn) do
    with [date] <- Plug.Conn.get_req_header(conn, "date"),
         {{_, _, _}, {_, _, _}} = datetime <-
           :httpd_util.convert_request_date(String.to_charlist(date)) do
      signed_at = :calendar.datetime_to_gregorian_seconds(datetime)
      now = :calendar.universal_time() |> :calendar.datetime_to_gregorian_seconds()

      if abs(now - signed_at) <= 300,
        do: :ok,
        else: {:error, "Signature date is outside the allowed window."}
    else
      _ -> {:error, "Invalid signature date."}
    end
  rescue
    _ -> {:error, "Invalid signature date."}
  end

  defp verify_digest(conn, raw_body, params) do
    signed_headers = String.split(params["headers"])

    if "digest" in signed_headers do
      expected = "SHA-256=" <> Base.encode64(:crypto.hash(:sha256, raw_body))

      case Plug.Conn.get_req_header(conn, "digest") do
        [^expected] -> :ok
        _ -> {:error, "Request body digest does not match."}
      end
    else
      {:error, "The request digest must be signed."}
    end
  end

  defp verification_string(conn, params) do
    method = conn.method |> String.downcase()
    target = conn.request_path <> query_string(conn.query_string)

    params["headers"]
    |> String.split()
    |> Enum.reduce_while({:ok, ""}, fn header, {:ok, acc} ->
      case header_value(conn, header, method, target) do
        {:ok, value} -> {:cont, {:ok, acc <> header <> ": " <> value <> "\n"}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, string} -> {:ok, String.trim_trailing(string, "\n")}
      error -> error
    end
  end

  defp header_value(_conn, "(request-target)", method, target), do: {:ok, "#{method} #{target}"}

  defp header_value(conn, "content-type", _method, _target) do
    value =
      conn.private[:activitypub_content_type] ||
        conn |> Plug.Conn.get_req_header("content-type") |> Enum.join(",")

    if value == "",
      do: {:error, "Signed header is missing: content-type"},
      else: {:ok, value}
  end

  defp header_value(conn, header, _method, _target) do
    case conn |> Plug.Conn.get_req_header(header) |> Enum.join(",") do
      "" -> {:error, "Signed header is missing: #{header}"}
      value -> {:ok, value}
    end
  end

  defp decode_signature(value) do
    case Base.decode64(value) do
      {:ok, signature} -> {:ok, signature}
      :error -> {:error, "Invalid signature encoding."}
    end
  end

  defp request_target(uri) do
    (uri.path || "/") <> query_string(uri.query)
  end

  defp query_string(nil), do: ""
  defp query_string(""), do: ""
  defp query_string(query), do: "?" <> query

  defp host_header(uri) do
    if uri.port && uri.port != URI.default_port(uri.scheme),
      do: "#{uri.host}:#{uri.port}",
      else: uri.host
  end
end
