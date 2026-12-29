defmodule EDA.Component.OverflowMenu.Group do
  @moduledoc """
  A group of an overflow menu: its items in `components`, under an optional `label`.
  """

  use EDA.Event.Access

  alias EDA.Component

  defstruct [:label, :components]

  @type t :: %__MODULE__{
          label: String.t() | nil,
          components: [EDA.Component.MenuActionItem.t() | map()] | nil
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      label: :maps.get("label", raw, nil),
      components: Component.parse_list(:maps.get("components", raw, nil))
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.OverflowMenu.Group do
  def encode(group, opts), do: group |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
