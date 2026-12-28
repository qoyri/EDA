defmodule EDA.Component.OverflowMenu do
  @moduledoc """
  A button that opens a menu of up to eight actions, in one to eight `groups`: each an
  `EDA.Component.OverflowMenu.Group` of `EDA.Component.MenuActionItem`s.

  It sits in an action row, beside buttons, or is the accessory of a section. The menu itself
  sends the bot nothing; choosing an item does, unless the item is a link.
  """

  use EDA.Event.Access

  defstruct [:id, :groups, type: :overflow_menu]

  @type t :: %__MODULE__{
          type: :overflow_menu,
          id: integer() | nil,
          groups: [EDA.Component.OverflowMenu.Group.t()]
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      groups:
        Enum.map(
          :maps.get("groups", raw, nil) || [],
          &EDA.Component.OverflowMenu.Group.from_raw/1
        )
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.OverflowMenu do
  def encode(component, opts), do: component |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
