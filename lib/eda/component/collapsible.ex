defmodule EDA.Component.Collapsible do
  @moduledoc """
  One to ten `items` a user opens and closes, each an `EDA.Component.Collapsible.Item` with a
  label and the components it shows when open.

  It sits at the top level of a message or in a container, never in another collapsible, and
  opening or closing an item sends the bot nothing.
  """

  use EDA.Event.Access

  defstruct [:id, :items, type: :collapsible]

  @type t :: %__MODULE__{
          type: :collapsible,
          id: integer() | nil,
          items: [EDA.Component.Collapsible.Item.t()]
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      items:
        Enum.map(:maps.get("items", raw, nil) || [], &EDA.Component.Collapsible.Item.from_raw/1)
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.Collapsible do
  def encode(component, opts), do: component |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
