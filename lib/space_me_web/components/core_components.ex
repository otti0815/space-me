defmodule SpaceMeWeb.CoreComponents do
  use Phoenix.Component

  attr :id, :string, default: nil
  attr :flash, :map, default: %{}
  attr :kind, :atom, values: [:info, :error], required: true

  def flash(assigns) do
    ~H"""
    <div
      :if={msg = Phoenix.Flash.get(@flash, @kind)}
      id={@id || "flash-#{@kind}"}
      class={"flash flash-#{@kind}"}
      role="alert"
    >
      {msg}
    </div>
    """
  end
end
