defmodule EDA.Component.MenuActionItem do
  @moduledoc """
  One action of an overflow menu. `style` is `:default`, `:danger` or `:link`; a link item has a
  `url` and no `custom_id`, and choosing it sends the bot nothing.
  """

  use EDA.Event.Access

  alias EDA.Component

  defstruct [
    :id,
    :style,
    :label,
    :description,
    :emoji,
    :custom_id,
    :url,
    :disabled,
    type: :menu_action_item
  ]

  @type t :: %__MODULE__{
          type: :menu_action_item,
          id: integer() | nil,
          style: Component.menu_item_style() | integer() | nil,
          label: String.t() | nil,
          description: String.t() | nil,
          emoji: EDA.Emoji.t() | nil,
          custom_id: String.t() | nil,
          url: String.t() | nil,
          disabled: boolean()
        }

  @doc false
  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      style: Component.menu_item_style(:maps.get("style", raw, nil)),
      label: :maps.get("label", raw, nil),
      description: :maps.get("description", raw, nil),
      emoji: Component.parse_emoji(:maps.get("emoji", raw, nil)),
      custom_id: :maps.get("custom_id", raw, nil),
      url: :maps.get("url", raw, nil),
      disabled: :maps.get("disabled", raw, nil) == true
    }
  end
end

defimpl Jason.Encoder, for: EDA.Component.MenuActionItem do
  def encode(component, opts), do: component |> EDA.Component.to_raw() |> Jason.Encode.map(opts)
end
