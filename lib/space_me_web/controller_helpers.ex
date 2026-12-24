defmodule SpaceMeWeb.ControllerHelpers do
  import Plug.Conn
  import Phoenix.Controller
  require Logger

  def error_message(message) when is_binary(message), do: message
  def error_message(%Ash.Error.Invalid{}), do: "Please check the entered values and try again."

  def error_message(error) do
    structure = if is_map(error), do: Map.get(error, :__struct__), else: :unknown
    Logger.error("Action failed with #{inspect(structure)}")
    "The action could not be completed. Please try again."
  end

  def redirect_back(conn, fallback) do
    target = conn.params["return_to"] || get_session(conn, :return_to) || fallback
    redirect(conn, to: safe_return_to(target, fallback))
  end

  def safe_return_to(path, fallback) when is_binary(path) do
    if String.starts_with?(path, "/") and not String.starts_with?(path, "//") and
         not String.contains?(path, "\\"),
       do: path,
       else: fallback
  end

  def safe_return_to(_, fallback), do: fallback

  def redirect_with_result(conn, result, success_message, fallback) do
    case result do
      {:ok, _} ->
        conn |> put_flash(:info, success_message) |> redirect_back(fallback)

      :ok ->
        conn |> put_flash(:info, success_message) |> redirect_back(fallback)

      {:error, error} ->
        conn |> put_flash(:error, error_message(error)) |> redirect_back(fallback)

      _ ->
        conn |> put_flash(:error, "The action could not be completed.") |> redirect_back(fallback)
    end
  end

  def remote_ip(conn) do
    conn.remote_ip
    |> :inet.ntoa()
    |> to_string()
  end
end
