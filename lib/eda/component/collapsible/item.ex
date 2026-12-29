defmodule EDA.Component.Collapsible.Item do
  @moduledoc """
  One item of a collapsible: its `label` and `description`, always shown, and the `components`
  shown while it is open. `expanded` says whether it starts open.
  """

  use EDA.Event.Access

  alias EDA.Component

  defstruct [:label, :description, :components, expanded: false]

  @type t :: %__MODULE__{
          label: String.t() | nil,
          description: String.t() | nil,
          expanded: boolean(),
          components: [EDA.Component.t()] | nil
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      label: :maps.get("label", raw, nil),
      description: :maps.get("description", raw, nil),
      expanded: :maps.get("expanded", raw, nil) == true,
      components: Component.parse_list(:maps.get("components", raw, nil))
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.Collapsible.Item do
  def encode(item, opts), do: item |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
