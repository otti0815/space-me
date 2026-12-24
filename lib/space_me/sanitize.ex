defmodule SpaceMe.Sanitize do
  def plain_text(nil), do: ""

  def plain_text(value) when is_binary(value) do
    case Floki.parse_fragment(value) do
      {:ok, tree} ->
        tree
        |> Floki.text(sep: "\n")
        |> String.replace(~r/\n{3,}/, "\n\n")
        |> String.trim()
        |> String.slice(0, 5000)

      {:error, _} ->
        value |> String.replace(~r/<[^>]*>/, "") |> String.trim() |> String.slice(0, 5000)
    end
  end

  def plain_text(_), do: ""

  def activity_html(value) do
    value
    |> to_string()
    |> Phoenix.HTML.html_escape()
    |> Phoenix.HTML.safe_to_string()
    |> String.replace("\n", "<br/>\n")
  end
end
