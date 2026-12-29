defmodule EDA.Component.ColorPicker do
  @moduledoc """
  A colour picker in a modal. `default` is the colour it opens on; in a submission, `value` is
  the colour chosen, or `nil` when the picker was not required and none was. Colours are RGB
  integers, `0xRRGGBB`.
  """

  use EDA.Event.Access

  defstruct [:id, :custom_id, :required, :default, :value, type: :color_picker]

  @type t :: %__MODULE__{
          type: :color_picker,
          id: integer() | nil,
          custom_id: String.t() | nil,
          required: boolean() | nil,
          default: 0..0xFFFFFF | nil,
          value: 0..0xFFFFFF | nil
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      custom_id: :maps.get("custom_id", raw, nil),
      required: :maps.get("required", raw, nil),
      default: :maps.get("default", raw, nil),
      value: :maps.get("value", raw, nil)
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.ColorPicker do
  def encode(component, opts), do: component |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
