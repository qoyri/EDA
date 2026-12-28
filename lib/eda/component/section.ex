defmodule EDA.Component.Section do
  @moduledoc """
  Up to three text displays with an `accessory` beside them: a thumbnail, a button or an
  overflow menu.
  """

  use EDA.Event.Access

  alias EDA.Component

  defstruct [:id, :components, :accessory, type: :section]

  @type t :: %__MODULE__{
          type: :section,
          id: integer() | nil,
          components: [EDA.Component.t()],
          accessory: EDA.Component.t() | nil
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      components: Component.parse_list(:maps.get("components", raw, nil)),
      accessory: Component.parse(:maps.get("accessory", raw, nil))
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.Section do
  def encode(component, opts), do: component |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
