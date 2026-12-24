defmodule SpaceMeWeb.Plugs.ActivityPubBody do
  import Plug.Conn

  @max_bytes 1_000_000

  def init(opts), do: opts

  def call(%{method: "POST", request_path: "/ap" <> _} = conn, _opts) do
    case read_body(conn, length: @max_bytes, read_length: 64_000) do
      {:ok, body, conn} ->
        original_content_type = conn |> get_req_header("content-type") |> List.first() || ""

        conn
        |> put_private(:activitypub_raw_body, body)
        |> put_private(:activitypub_content_type, original_content_type)
        |> put_req_header("content-type", "application/x-space-me-activitypub")

      {:more, _body, conn} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(413, Jason.encode!(%{"error" => "Activity payload is too large."}))
        |> halt()
    end
  end

  def call(conn, _opts), do: conn
end
