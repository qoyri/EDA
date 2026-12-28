defmodule EDA.Component.MenusAndCollapsiblesTest do
  @moduledoc """
  Overflow menus, collapsibles and thumbnail sizes: built, read from what Discord sends, and
  sent back as Discord takes them.
  """

  use ExUnit.Case, async: true

  import EDA.Component

  alias EDA.Component

  alias EDA.Component.{
    ActionRow,
    Collapsible,
    MenuActionItem,
    OverflowMenu,
    Section,
    TextDisplay,
    Thumbnail
  }

  describe "menu_item/2" do
    test "type 26, the default style, with what it shows" do
      item = menu_item("Edit", custom_id: "edit", description: "Change it", emoji: "✏️")

      assert %MenuActionItem{
               type: :menu_action_item,
               style: :default,
               label: "Edit",
               custom_id: "edit",
               description: "Change it",
               emoji: %EDA.Emoji{name: "✏️"}
             } = item

      assert Component.to_raw(item) == %{
               type: 26,
               style: 1,
               label: "Edit",
               custom_id: "edit",
               description: "Change it",
               emoji: %{name: "✏️"}
             }
    end

    test "its danger style is 2, where a button's is 4" do
      assert Component.to_raw(menu_item("Delete", custom_id: "d", style: :danger)).style == 2
      assert Component.to_raw(button("Delete", custom_id: "d", style: :danger)).style == 4
    end

    test "a link item has a url and no custom_id" do
      item = link_menu_item("Docs", "https://example.com/docs")

      assert %MenuActionItem{style: :link, url: "https://example.com/docs", custom_id: nil} = item
      assert Component.to_raw(item) == %{type: 26, style: 3, label: "Docs", url: item.url}

      assert_raise ArgumentError, ~r/requires :url/, fn -> menu_item("Docs", style: :link) end

      assert_raise ArgumentError, ~r/no :custom_id/, fn ->
        menu_item("Docs", style: :link, url: "https://example.com", custom_id: "x")
      end
    end

    test "any other item needs a custom_id and takes no url" do
      assert_raise ArgumentError, ~r/requires :custom_id/, fn -> menu_item("Edit") end

      assert_raise ArgumentError, ~r/only a :link/, fn ->
        menu_item("Edit", custom_id: "e", url: "https://example.com")
      end
    end

    test "refuses an unknown style, and what is too long" do
      assert_raise ArgumentError, ~r/unknown menu item style :primary/, fn ->
        menu_item("Edit", custom_id: "e", style: :primary)
      end

      assert_raise ArgumentError, ~r/label must be 1–80/, fn ->
        menu_item(String.duplicate("a", 81), custom_id: "e")
      end

      assert_raise ArgumentError, ~r/label must be 1–80/, fn -> menu_item("", custom_id: "e") end

      assert_raise ArgumentError, ~r/description must be 1–100/, fn ->
        menu_item("Edit", custom_id: "e", description: String.duplicate("a", 101))
      end

      assert_raise ArgumentError, ~r/custom_id must be 1–100/, fn ->
        menu_item("Edit", custom_id: String.duplicate("a", 101))
      end

      assert_raise ArgumentError, ~r/url must be 1–512/, fn ->
        link_menu_item("Docs", "https://example.com/" <> String.duplicate("a", 500))
      end
    end
  end

  describe "overflow_menu/1" do
    test "type 25: loose items go in one group without a header" do
      menu = overflow_menu([menu_item("A", custom_id: "a"), menu_item("B", custom_id: "b")])

      assert %OverflowMenu{
               type: :overflow_menu,
               groups: [%OverflowMenu.Group{label: nil, components: [_, _]}]
             } = menu

      assert Component.to_raw(menu) == %{
               type: 25,
               groups: [
                 %{
                   components: [
                     %{type: 26, style: 1, label: "A", custom_id: "a"},
                     %{type: 26, style: 1, label: "B", custom_id: "b"}
                   ]
                 }
               ]
             }
    end

    test "groups keep their headers" do
      menu =
        overflow_menu([
          menu_group([menu_item("Mute", custom_id: "mute")], label: "Moderation"),
          menu_group([menu_item("Profile", custom_id: "profile")])
        ])

      assert [%{label: "Moderation", components: [_]}, %{components: [_]} = second] =
               Component.to_raw(menu).groups

      refute Map.has_key?(second, :label)
    end

    test "encodes to the JSON Discord takes" do
      json =
        [menu_item("A", custom_id: "a")]
        |> overflow_menu()
        |> Jason.encode!()
        |> Jason.decode!()

      assert json == %{
               "type" => 25,
               "groups" => [
                 %{
                   "components" => [
                     %{"type" => 26, "style" => 1, "label" => "A", "custom_id" => "a"}
                   ]
                 }
               ]
             }
    end

    test "holds 8 items in all, in 8 groups at most" do
      items = for i <- 1..8, do: menu_item("I#{i}", custom_id: "i#{i}")
      assert %OverflowMenu{} = overflow_menu(items)
      assert %OverflowMenu{} = overflow_menu(Enum.map(items, &menu_group([&1])))

      assert_raise ArgumentError, ~r/1–8 items/, fn ->
        overflow_menu(items ++ [menu_item("I9", custom_id: "i9")])
      end

      assert_raise ArgumentError, ~r/more than 8 items across/, fn ->
        overflow_menu([menu_group(items), menu_group([menu_item("I9", custom_id: "i9")])])
      end

      assert_raise ArgumentError, ~r/at least one item/, fn -> overflow_menu([]) end
    end

    test "does not mix loose items with groups" do
      assert_raise ArgumentError, ~r/items or groups, not both/, fn ->
        overflow_menu([
          menu_item("A", custom_id: "a"),
          menu_group([menu_item("B", custom_id: "b")])
        ])
      end
    end
  end

  describe "menu_group/2" do
    test "takes menu items only, and a header of 80 characters at most" do
      assert_raise ArgumentError, ~r/menu_item\/2/, fn ->
        menu_group([button("A", custom_id: "a")])
      end

      assert_raise ArgumentError, ~r/1–8 items/, fn -> menu_group([]) end

      assert_raise ArgumentError, ~r/label must be 1–80/, fn ->
        menu_group([menu_item("A", custom_id: "a")], label: String.duplicate("a", 81))
      end
    end
  end

  describe "where an overflow menu goes" do
    test "in an action row, beside buttons, five in all" do
      menu = overflow_menu([menu_item("A", custom_id: "a")])
      buttons = for i <- 1..4, do: button("B#{i}", custom_id: "b#{i}")

      assert %ActionRow{components: [_, _, _, _, %OverflowMenu{}]} = action_row(buttons ++ [menu])

      assert_raise ArgumentError, ~r/more than 5 buttons and overflow menus/, fn ->
        action_row(buttons ++ [menu, menu])
      end
    end

    test "not beside a select menu" do
      menu = overflow_menu([menu_item("A", custom_id: "a")])
      select = string_select("s", [select_option("X", "x")])

      assert_raise ArgumentError, ~r/cannot mix select menus/, fn ->
        action_row([select, menu])
      end
    end

    test "as the accessory of a section" do
      menu = overflow_menu([menu_item("A", custom_id: "a")])

      assert %Section{accessory: %OverflowMenu{}} = section(text_display("Hi"), accessory: menu)
    end
  end

  describe "collapsible/1" do
    test "type 24, each item with its label and the components it opens on" do
      collapsible =
        collapsible([
          collapsible_item("Rules", [text_display("Be kind.")], expanded: true),
          collapsible_item("Schedule", [text_display("Friday")], description: "Weekly")
        ])

      assert %Collapsible{
               type: :collapsible,
               items: [
                 %Collapsible.Item{label: "Rules", expanded: true, components: [%TextDisplay{}]},
                 %Collapsible.Item{label: "Schedule", expanded: false, description: "Weekly"}
               ]
             } = collapsible

      assert Component.to_raw(collapsible) == %{
               type: 24,
               items: [
                 %{
                   label: "Rules",
                   expanded: true,
                   components: [%{type: 10, content: "Be kind."}]
                 },
                 %{
                   label: "Schedule",
                   description: "Weekly",
                   expanded: false,
                   components: [%{type: 10, content: "Friday"}]
                 }
               ]
             }
    end

    test "holds 1 to 10 items" do
      item = collapsible_item("A", [text_display("a")])

      assert %Collapsible{} = collapsible(List.duplicate(item, 10))
      assert_raise ArgumentError, ~r/1–10 items/, fn -> collapsible([]) end
      assert_raise ArgumentError, ~r/1–10 items/, fn -> collapsible(List.duplicate(item, 11)) end
    end

    test "goes in a container" do
      item = collapsible_item("A", [text_display("a")])

      assert %{type: 17, components: [%{type: 24}]} =
               Component.to_raw(container(components: [collapsible([item])]))
    end
  end

  describe "collapsible_item/3" do
    test "holds layout and content, and a menu in an action row" do
      row = action_row([overflow_menu([menu_item("A", custom_id: "a")])])

      assert %Collapsible.Item{components: [_, _, _]} =
               collapsible_item("A", [text_display("a"), separator(), row])
    end

    test "cannot hold a collapsible, a container or a bare button" do
      inner = collapsible([collapsible_item("B", [text_display("b")])])

      for {child, kind} <- [
            {inner, ":collapsible"},
            {container(components: [text_display("c")]), ":container"},
            {button("B", custom_id: "b"), ":button"}
          ] do
        assert_raise ArgumentError, ~r/a collapsible item holds .*, got: #{kind}/, fn ->
          collapsible_item("A", [child])
        end
      end
    end

    test "needs a component, and a label of 1 to 100 characters" do
      assert_raise ArgumentError, ~r/at least one component/, fn -> collapsible_item("A", []) end

      assert_raise ArgumentError, ~r/label must be 1–100/, fn ->
        collapsible_item("", [text_display("a")])
      end

      assert_raise ArgumentError, ~r/label must be 1–100/, fn ->
        collapsible_item(String.duplicate("a", 101), [text_display("a")])
      end

      assert_raise ArgumentError, ~r/description must be 1–100/, fn ->
        collapsible_item("A", [text_display("a")], description: String.duplicate("a", 101))
      end
    end
  end

  describe "thumbnail/2 with a size" do
    test "each size is the integer Discord documents" do
      for {size, value} <- [
            large_responsive: 0,
            large: 1,
            medium_responsive: 2,
            medium: 3,
            small: 4
          ] do
        thumbnail = thumbnail("https://example.com/a.png", size: size)

        assert %Thumbnail{size: ^size} = thumbnail
        assert Component.to_raw(thumbnail).size == value
      end
    end

    test "is left out when not given, so Discord applies its default" do
      refute Map.has_key?(Component.to_raw(thumbnail("https://example.com/a.png")), :size)
    end

    test "refuses a size it does not know, where it is written" do
      assert_raise ArgumentError, ~r/unknown thumbnail size :tiny/, fn ->
        thumbnail("https://example.com/a.png", size: :tiny)
      end
    end
  end

  describe "received" do
    test "an overflow menu, down to its items" do
      raw = %{
        "type" => 25,
        "id" => 4,
        "groups" => [
          %{
            "label" => "Moderation",
            "components" => [
              %{
                "type" => 26,
                "id" => 5,
                "style" => 2,
                "label" => "Ban",
                "description" => "For good",
                "custom_id" => "ban",
                "emoji" => %{"id" => nil, "name" => "🔨"}
              },
              %{"type" => 26, "id" => 6, "style" => 3, "label" => "Docs", "url" => "https://d.gg"}
            ]
          }
        ]
      }

      assert %OverflowMenu{
               id: 4,
               groups: [
                 %OverflowMenu.Group{
                   label: "Moderation",
                   components: [
                     %MenuActionItem{
                       id: 5,
                       style: :danger,
                       label: "Ban",
                       description: "For good",
                       custom_id: "ban",
                       emoji: %EDA.Emoji{name: "🔨"},
                       disabled: false
                     },
                     %MenuActionItem{id: 6, style: :link, url: "https://d.gg", custom_id: nil}
                   ]
                 }
               ]
             } = menu = Component.from_raw(raw)

      assert %{
               type: 25,
               id: 4,
               groups: [
                 %{
                   label: "Moderation",
                   components: [
                     %{type: 26, id: 5, style: 2, custom_id: "ban"},
                     %{type: 26, id: 6, style: 3, url: "https://d.gg"}
                   ]
                 }
               ]
             } = Component.to_raw(menu)
    end

    test "a style Discord adds later stays its integer, and is sent back as it came" do
      item = Component.from_raw(%{"type" => 26, "style" => 9, "label" => "?", "custom_id" => "x"})

      assert %MenuActionItem{style: 9} = item
      assert Component.to_raw(item).style == 9
    end

    test "a collapsible, down to what its items hold" do
      raw = %{
        "type" => 24,
        "id" => 2,
        "items" => [
          %{
            "label" => "Rules",
            "description" => "Read them",
            "expanded" => true,
            "components" => [
              %{"type" => 10, "id" => 3, "content" => "Be kind."},
              %{
                "type" => 1,
                "id" => 4,
                "components" => [
                  %{"type" => 2, "id" => 5, "style" => 1, "label" => "OK", "custom_id" => "ok"}
                ]
              }
            ]
          },
          %{"label" => "More", "components" => [%{"type" => 14, "id" => 6}]}
        ]
      }

      assert %Collapsible{
               id: 2,
               items: [
                 %Collapsible.Item{
                   label: "Rules",
                   description: "Read them",
                   expanded: true,
                   components: [
                     %TextDisplay{content: "Be kind."},
                     %ActionRow{components: [%Component.Button{custom_id: "ok"}]}
                   ]
                 },
                 %Collapsible.Item{label: "More", expanded: false, components: [_separator]}
               ]
             } = collapsible = Component.from_raw(raw)

      assert %{
               type: 24,
               items: [
                 %{label: "Rules", expanded: true, components: [%{type: 10}, %{type: 1}]},
                 %{label: "More", expanded: false, components: [%{type: 14}]}
               ]
             } = Component.to_raw(collapsible)
    end

    test "in a message, among its other components" do
      message =
        EDA.Message.from_raw(%{
          "components" => [
            %{
              "type" => 17,
              "components" => [
                %{"type" => 24, "items" => [%{"label" => "A", "components" => []}]},
                %{
                  "type" => 9,
                  "components" => [%{"type" => 10, "content" => "x"}],
                  "accessory" => %{"type" => 25, "groups" => []}
                }
              ]
            }
          ]
        })

      assert [
               %Component.Container{
                 components: [%Collapsible{}, %Section{accessory: %OverflowMenu{groups: []}}]
               }
             ] = message.components
    end

    test "a thumbnail's size, and one Discord adds later" do
      media = %{"url" => "https://example.com/a.png"}

      assert %Thumbnail{size: :medium} =
               Component.from_raw(%{"type" => 11, "media" => media, "size" => 3})

      assert %Thumbnail{size: nil} = Component.from_raw(%{"type" => 11, "media" => media})

      later = Component.from_raw(%{"type" => 11, "media" => media, "size" => 7})
      assert %Thumbnail{size: 7} = later
      assert Component.to_raw(later).size == 7
    end
  end

  describe "disable_all/1" do
    test "disables the items of an overflow menu, in a row or beside a section" do
      menu = overflow_menu([menu_item("A", custom_id: "a"), link_menu_item("B", "https://b.c")])

      [row, section] =
        disable_all([action_row([menu]), section(text_display("x"), accessory: menu)])

      for %OverflowMenu{groups: [group]} <- [hd(row.components), section.accessory] do
        assert Enum.map(group.components, & &1.disabled) == [true, true]
      end
    end

    test "reaches what a collapsible holds" do
      collapsible =
        collapsible([
          collapsible_item("A", [
            text_display("x"),
            action_row([
              button("B", custom_id: "b"),
              overflow_menu([menu_item("C", custom_id: "c")])
            ])
          ])
        ])

      [%Collapsible{items: [%{components: [text, row]}]}] = disable_all([collapsible])

      assert %TextDisplay{} = text

      assert [%{disabled: true}, %OverflowMenu{groups: [%{components: [%{disabled: true}]}]}] =
               row.components
    end

    test "does the same on the maps Discord sends" do
      raw = %{
        "type" => 24,
        "items" => [
          %{
            "label" => "A",
            "components" => [
              %{
                "type" => 1,
                "components" => [
                  %{
                    "type" => 25,
                    "groups" => [
                      %{"components" => [%{"type" => 26, "label" => "C", "custom_id" => "c"}]}
                    ]
                  }
                ]
              }
            ]
          }
        ]
      }

      [disabled] = disable_all([raw])

      assert get_in(disabled, [
               "items",
               Access.at(0),
               "components",
               Access.at(0),
               "components",
               Access.at(0),
               "groups",
               Access.at(0),
               "components",
               Access.at(0),
               "disabled"
             ]) == true
    end

    test "leaves a media gallery's items alone" do
      gallery = media_gallery([media_item("https://example.com/a.png")])
      assert disable_all([gallery]) == [gallery]
    end
  end
end
