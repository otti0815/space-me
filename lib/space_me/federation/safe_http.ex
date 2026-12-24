defmodule SpaceMe.Federation.SafeHTTP do
  import Bitwise

  alias SpaceMe.URLs

  def get_json(url) do
    with :ok <- validate_url(url),
         {:ok, response} <- request(:get, url, [], nil),
         {:ok, body} <- decode_body(response.body) do
      {:ok, body}
    end
  end

  def post_json(url, body, headers) do
    with :ok <- validate_url(url),
         {:ok, response} <- request(:post, url, headers, body) do
      {:ok, response}
    end
  end

  def validate_url(url) do
    with true <- URLs.valid_http_url?(url) || {:error, "Invalid federation URL."},
         uri <- URI.parse(url),
         true <- public_host?(uri.host) || {:error, "Federation URL host is not allowed."} do
      :ok
    end
  end

  defp request(method, url, headers, body) do
    options = [
      headers: headers,
      decode_body: false,
      max_redirects: 0,
      retry: false,
      receive_timeout: 10_000,
      connect_options: [timeout: 5_000]
    ]

    result =
      case method do
        :get -> Req.get(url, options)
        :post -> Req.post(url, Keyword.put(options, :body, body))
      end

    case result do
      {:ok, %{status: status} = response} when status in 200..299 -> {:ok, response}
      {:ok, %{status: status}} -> {:error, {:http_status, status}}
      {:error, error} -> {:error, error}
    end
  rescue
    error -> {:error, error}
  end

  defp decode_body(body) when is_map(body), do: {:ok, body}

  defp decode_body(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, map} when is_map(map) -> {:ok, map}
      {:ok, _} -> {:error, "Expected a JSON object."}
      {:error, _} -> {:error, "Invalid JSON response."}
    end
  end

  defp decode_body(_), do: {:error, "Empty federation response."}

  defp public_host?(host) do
    if Application.get_env(:space_me, :allow_private_http, false) do
      true
    else
      ipv4 = :inet.getaddrs(String.to_charlist(host), :inet)
      ipv6 = :inet.getaddrs(String.to_charlist(host), :inet6)

      case {ipv4, ipv6} do
        {{:ok, [_ | _] = addresses}, _} -> Enum.all?(addresses, &public_ipv4?/1)
        {_, {:ok, [_ | _] = addresses}} -> Enum.all?(addresses, &public_ipv6?/1)
        _ -> false
      end
    end
  rescue
    _ -> false
  end

  defp public_ipv4?({0, _, _, _}), do: false
  defp public_ipv4?({10, _, _, _}), do: false
  defp public_ipv4?({100, second, _, _}) when second in 64..127, do: false
  defp public_ipv4?({127, _, _, _}), do: false
  defp public_ipv4?({169, 254, _, _}), do: false
  defp public_ipv4?({172, second, _, _}) when second in 16..31, do: false
  defp public_ipv4?({192, 0, 0, _}), do: false
  defp public_ipv4?({192, 168, _, _}), do: false
  defp public_ipv4?({198, second, _, _}) when second in 18..19, do: false
  defp public_ipv4?({224, _, _, _}), do: false
  defp public_ipv4?({255, 255, 255, 255}), do: false
  defp public_ipv4?(_), do: true

  defp public_ipv6?({0, 0, 0, 0, 0, 0, 0, 0}), do: false
  defp public_ipv6?({0, 0, 0, 0, 0, 0, 0, 1}), do: false
  defp public_ipv6?({0, 0, 0, 0, 0, 65_535, _, _}), do: false
  defp public_ipv6?({first, _, _, _, _, _, _, _}) when band(first, 0xFE00) == 0xFC00, do: false
  defp public_ipv6?({first, _, _, _, _, _, _, _}) when band(first, 0xFFC0) == 0xFE80, do: false
  defp public_ipv6?({first, _, _, _, _, _, _, _}) when band(first, 0xFF00) == 0xFF00, do: false
  defp public_ipv6?(_), do: true
end
