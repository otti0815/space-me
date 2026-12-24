defmodule SpaceMeWeb.Layouts do
  use SpaceMeWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true

  def flash_group(assigns) do
    ~H"""
    <div class="flash-group" aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />
    </div>
    """
  end
end
