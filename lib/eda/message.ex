defmodule EDA.Message do
  @moduledoc """
  A Discord message, from the REST API or from `MESSAGE_CREATE` and `MESSAGE_UPDATE`.

  The two gateway events deliver this struct itself, so what a bot receives can be passed
  straight to `reply/2`, `edit/2`, `react/2` or `delete/2`. They add `guild_id`, `member` and
  `channel_type`, which a message fetched over REST does not carry.

  Every field Discord documents is kept, each nested object as its struct: embeds are
  `EDA.Embed`, components `EDA.Component` structs, `message_reference` an
  `EDA.Message.Reference`, `sticker_items` `EDA.Sticker.Item`s, `interaction_metadata`,
  `call`, `activity`, `role_subscription_data`, `shared_client_theme` and `mention_channels`
  their `EDA.Message.*` structs, `application` an `EDA.App` and `resolved` an `EDA.Resolved`.

  `actor` is the user who caused the message when that is not its `author`: on the
  `:user_join` message of a bot, the user who added it.

  A forwarded message has `message_reference.type == :forward` and the message it forwards in
  `message_snapshots`, as a partial `EDA.Message`: Discord wraps each in a `message` key, which
  EDA leaves out.

  Without the `MESSAGE_CONTENT` intent, `content`, `embeds`, `attachments` and `components`
  arrive empty and `poll` is absent, for messages the bot is neither mentioned in nor the
  author of.
  """
  use EDA.Event.Access

  @types %{
    0 => :default,
    1 => :recipient_add,
    2 => :recipient_remove,
    3 => :call,
    4 => :channel_name_change,
    5 => :channel_icon_change,
    6 => :channel_pinned_message,
    7 => :user_join,
    8 => :guild_boost,
    9 => :guild_boost_tier_1,
    10 => :guild_boost_tier_2,
    11 => :guild_boost_tier_3,
    12 => :channel_follow_add,
    14 => :guild_discovery_disqualified,
    15 => :guild_discovery_requalified,
    16 => :guild_discovery_grace_period_initial_warning,
    17 => :guild_discovery_grace_period_final_warning,
    18 => :thread_created,
    19 => :reply,
    20 => :chat_input_command,
    21 => :thread_starter_message,
    22 => :guild_invite_reminder,
    23 => :context_menu_command,
    24 => :auto_moderation_action,
    25 => :role_subscription_purchase,
    26 => :interaction_premium_upsell,
    27 => :stage_start,
    28 => :stage_end,
    29 => :stage_speaker,
    31 => :stage_topic,
    32 => :guild_application_premium_subscription,
    36 => :guild_incident_alert_mode_enabled,
    37 => :guild_incident_alert_mode_disabled,
    38 => :guild_incident_report_raid,
    39 => :guild_incident_report_false_alarm,
    44 => :purchase_notification,
    46 => :poll_result
  }

  # A message is not cached, so a map past its compact form costs nothing held in bulk; its
  # fields stay flat, as Discord sends them. The limit matters for what the cache holds by the
  # thousand; see test/eda/cached_struct_size_test.exs.
  # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
  defstruct [
    :id,
    :channel_id,
    :guild_id,
    :author,
    :content,
    :timestamp,
    :edited_timestamp,
    :tts,
    :mention_everyone,
    :mentions,
    :mention_roles,
    :attachments,
    :embeds,
    :reactions,
    :pinned,
    :type,
    :member,
    :referenced_message,
    :message_reference,
    :components,
    :sticker_items,
    :poll,
    :webhook_id,
    :application_id,
    :flags,
    :interaction_metadata,
    :message_snapshots,
    :thread,
    :mention_channels,
    :nonce,
    :position,
    :activity,
    :application,
    :call,
    :role_subscription_data,
    :resolved,
    :shared_client_theme,
    :channel_type,
    :actor
  ]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          channel_id: String.t() | nil,
          guild_id: String.t() | nil,
          author: EDA.User.t() | nil,
          content: String.t() | nil,
          timestamp: DateTime.t() | nil,
          edited_timestamp: DateTime.t() | nil,
          tts: boolean() | nil,
          mention_everyone: boolean() | nil,
          mentions: [EDA.User.t()] | nil,
          mention_roles: [String.t()] | nil,
          attachments: [EDA.Attachment.t()] | nil,
          embeds: [EDA.Embed.t()] | nil,
          reactions: [EDA.Reaction.t()] | nil,
          pinned: boolean() | nil,
          type: atom() | integer() | nil,
          member: EDA.Member.t() | nil,
          referenced_message: t() | nil,
          message_reference: EDA.Message.Reference.t() | nil,
          components: [EDA.Component.t()] | nil,
          sticker_items: [EDA.Sticker.Item.t()] | nil,
          poll: EDA.Poll.t() | nil,
          webhook_id: String.t() | nil,
          application_id: String.t() | nil,
          flags: non_neg_integer() | nil,
          interaction_metadata: EDA.Message.InteractionMetadata.t() | nil,
          message_snapshots: [t()] | nil,
          thread: EDA.Channel.t() | nil,
          mention_channels: [EDA.Message.ChannelMention.t()] | nil,
          nonce: String.t() | integer() | nil,
          position: integer() | nil,
          activity: EDA.Message.Activity.t() | nil,
          application: EDA.App.t() | nil,
          call: EDA.Message.Call.t() | nil,
          role_subscription_data: EDA.Message.RoleSubscriptionData.t() | nil,
          resolved: EDA.Resolved.t() | nil,
          shared_client_theme: EDA.Message.SharedClientTheme.t() | nil,
          channel_type: EDA.Channel.channel_type() | nil,
          actor: EDA.User.t() | nil
        }

  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      channel_id: :maps.get("channel_id", raw, nil),
      guild_id: :maps.get("guild_id", raw, nil),
      author: parse_user(:maps.get("author", raw, nil)),
      content: :maps.get("content", raw, nil),
      timestamp: EDA.Timestamp.parse(:maps.get("timestamp", raw, nil)),
      edited_timestamp: EDA.Timestamp.parse(:maps.get("edited_timestamp", raw, nil)),
      tts: :maps.get("tts", raw, nil),
      mention_everyone: :maps.get("mention_everyone", raw, nil),
      mentions: parse_mentions(:maps.get("mentions", raw, nil), :maps.get("guild_id", raw, nil)),
      mention_roles: :maps.get("mention_roles", raw, nil),
      attachments: parse_attachments(:maps.get("attachments", raw, nil)),
      embeds: parse_list(:maps.get("embeds", raw, nil), &EDA.Embed.from_raw/1),
      reactions: parse_reactions(:maps.get("reactions", raw, nil)),
      pinned: :maps.get("pinned", raw, nil),
      type: EDA.Enum.name(@types, :maps.get("type", raw, nil)),
      member: parse_member(:maps.get("member", raw, nil)),
      referenced_message: parse_message(:maps.get("referenced_message", raw, nil)),
      message_reference: EDA.Message.Reference.from_raw(:maps.get("message_reference", raw, nil)),
      components: parse_list(:maps.get("components", raw, nil), &EDA.Component.from_raw/1),
      sticker_items:
        parse_list(:maps.get("sticker_items", raw, nil), &EDA.Sticker.Item.from_raw/1),
      poll: parse_poll(:maps.get("poll", raw, nil)),
      webhook_id: :maps.get("webhook_id", raw, nil),
      application_id: :maps.get("application_id", raw, nil),
      flags: :maps.get("flags", raw, nil),
      interaction_metadata:
        EDA.Message.InteractionMetadata.from_raw(:maps.get("interaction_metadata", raw, nil)),
      message_snapshots: parse_list(:maps.get("message_snapshots", raw, nil), &parse_snapshot/1),
      thread: parse_thread(:maps.get("thread", raw, nil)),
      mention_channels:
        parse_list(
          :maps.get("mention_channels", raw, nil),
          &EDA.Message.ChannelMention.from_raw/1
        ),
      nonce: :maps.get("nonce", raw, nil),
      position: :maps.get("position", raw, nil),
      activity: EDA.Message.Activity.from_raw(:maps.get("activity", raw, nil)),
      application: parse_application(:maps.get("application", raw, nil)),
      call: EDA.Message.Call.from_raw(:maps.get("call", raw, nil)),
      role_subscription_data:
        EDA.Message.RoleSubscriptionData.from_raw(:maps.get("role_subscription_data", raw, nil)),
      resolved: EDA.Resolved.from_raw(:maps.get("resolved", raw, nil)),
      shared_client_theme:
        EDA.Message.SharedClientTheme.from_raw(:maps.get("shared_client_theme", raw, nil)),
      channel_type: EDA.Channel.type_name(:maps.get("channel_type", raw, nil)),
      actor: parse_user(:maps.get("actor", raw, nil))
    }
  end

  # A forwarded message's snapshot wraps the partial message in `message`; the list holds the
  # messages themselves.
  defp parse_snapshot(%{"message" => message}), do: from_raw(message)
  defp parse_snapshot(raw), do: from_raw(raw)

  defp parse_application(nil), do: nil
  defp parse_application(raw), do: EDA.App.from_raw(raw)

  defp parse_list(nil, _parse), do: nil
  defp parse_list(list, parse) when is_list(list), do: Enum.map(list, parse)

  defp parse_user(nil), do: nil
  defp parse_user(raw) when is_map(raw), do: EDA.User.from_raw(raw)

  # In a guild, each mentioned user carries their partial member, which gets the guild's id.
  defp parse_mentions(nil, _guild_id), do: nil

  defp parse_mentions(list, guild_id) when is_list(list) do
    Enum.map(list, fn raw ->
      case EDA.User.from_raw(raw) do
        %EDA.User{member: %EDA.Member{} = member} = user ->
          %{user | member: %{member | guild_id: guild_id}}

        user ->
          user
      end
    end)
  end

  defp parse_member(nil), do: nil
  defp parse_member(raw) when is_map(raw), do: EDA.Member.from_raw(raw)

  defp parse_attachments(nil), do: nil
  defp parse_attachments(list) when is_list(list), do: Enum.map(list, &EDA.Attachment.from_raw/1)

  defp parse_reactions(nil), do: nil
  defp parse_reactions(list) when is_list(list), do: Enum.map(list, &EDA.Reaction.from_raw/1)

  defp parse_message(nil), do: nil
  defp parse_message(raw) when is_map(raw), do: from_raw(raw)

  defp parse_thread(nil), do: nil
  defp parse_thread(raw) when is_map(raw), do: EDA.Channel.from_raw(raw)

  defp parse_poll(nil), do: nil
  defp parse_poll(raw) when is_map(raw), do: EDA.Poll.from_raw(raw)

  @doc """
  What the message is — ephemeral, a voice message, a forward… — from `flags`, as
  `EDA.Message.Flags` names them. Accepts a struct or a raw map, and gives `[]` when Discord sent
  none.

      iex> EDA.Message.flags(%EDA.Message{flags: 8256})
      [:ephemeral, :is_voice_message]
  """
  @spec flags(t() | map()) :: [EDA.Message.Flags.flag()]
  def flags(%__MODULE__{flags: flags}), do: EDA.Message.Flags.to_list(flags)
  def flags(%{"flags" => flags}), do: EDA.Message.Flags.to_list(flags)
  def flags(_), do: []

  @doc """
  Whether `flags` carries a flag.

      iex> EDA.Message.flag?(%EDA.Message{flags: 8256}, :ephemeral)
      true
  """
  @spec flag?(t() | map(), EDA.Message.Flags.flag()) :: boolean()
  def flag?(%__MODULE__{flags: flags}, flag), do: EDA.Message.Flags.has?(flags, flag)
  def flag?(%{"flags" => flags}, flag), do: EDA.Message.Flags.has?(flags, flag)
  def flag?(_, _flag), do: false

  # ── Reading a message ──

  @doc """
  The message's link, as Discord's "Copy Message Link" gives it.

      iex> EDA.Message.url(%EDA.Message{guild_id: "1", channel_id: "2", id: "3"})
      "https://discord.com/channels/1/2/3"
      iex> EDA.Message.url(%EDA.Message{channel_id: "2", id: "3"})
      "https://discord.com/channels/@me/2/3"
  """
  @spec url(t()) :: String.t()
  def url(%__MODULE__{guild_id: guild_id, channel_id: channel_id, id: id}),
    do: "https://discord.com/channels/#{guild_id || "@me"}/#{channel_id}/#{id}"

  @link ~r"https?://(?:(?:ptb|canary)\.)?discord(?:app)?\.com/channels/(\d+|@me)/(\d+)/(\d+)"

  @doc """
  Reads a message link, as `url/1` writes it, in any of Discord's domains. `guild_id` is `nil`
  for a DM.

      iex> EDA.Message.parse_link("see https://canary.discord.com/channels/1/2/3 there")
      {:ok, %{guild_id: "1", channel_id: "2", message_id: "3"}}
      iex> EDA.Message.parse_link("https://discord.com/channels/@me/2/3")
      {:ok, %{guild_id: nil, channel_id: "2", message_id: "3"}}
      iex> EDA.Message.parse_link("nothing here")
      :error
  """
  @spec parse_link(String.t()) ::
          {:ok, %{guild_id: String.t() | nil, channel_id: String.t(), message_id: String.t()}}
          | :error
  def parse_link(text) when is_binary(text) do
    case Regex.run(@link, text, capture: :all_but_first) do
      [guild, channel, message] ->
        {:ok,
         %{guild_id: if(guild != "@me", do: guild), channel_id: channel, message_id: message}}

      nil ->
        :error
    end
  end

  @doc """
  Whether the message mentions a user, a role, or everyone (`:everyone`, which covers `@here`
  too). Takes an `EDA.User`, an `EDA.Member`, an `EDA.Role` or `:everyone`.
  """
  @spec mentions?(t(), EDA.User.t() | EDA.Member.t() | EDA.Role.t() | :everyone) :: boolean()
  def mentions?(%__MODULE__{mention_everyone: everyone}, :everyone), do: everyone == true

  def mentions?(%__MODULE__{mention_roles: roles}, %EDA.Role{id: id}), do: id in (roles || [])

  def mentions?(%__MODULE__{} = message, %EDA.Member{user: %EDA.User{} = user}),
    do: mentions?(message, user)

  def mentions?(%__MODULE__{mentions: users}, %EDA.User{id: id}),
    do: Enum.any?(users || [], &(&1.id == id))

  @invite ~r"(?:https?://)?(?:www\.)?(?:discord\.gg|discord(?:app)?\.com/invite)/([\w-]{2,})"i

  @doc """
  The invite codes the message's content links to, for an anti-advertising filter.

      iex> EDA.Message.invites(%EDA.Message{content: "join discord.gg/abc or https://discord.com/invite/xyz-1"})
      ["abc", "xyz-1"]
  """
  @spec invites(t()) :: [String.t()]
  def invites(%__MODULE__{content: content}) when is_binary(content),
    do: @invite |> Regex.scan(content, capture: :all_but_first) |> List.flatten()

  def invites(%__MODULE__{}), do: []

  @doc "Whether a webhook sent the message."
  @spec webhook?(t()) :: boolean()
  def webhook?(%__MODULE__{webhook_id: id}), do: id != nil

  @doc """
  Whether the message is one Discord wrote — a join, a boost, a pin, a thread created… — rather
  than one a user or an app sent.
  """
  @spec system?(t()) :: boolean()
  def system?(%__MODULE__{type: type}),
    do: type not in [:default, :reply, :chat_input_command, :context_menu_command, nil]

  @undeletable [
    :recipient_add,
    :recipient_remove,
    :call,
    :channel_name_change,
    :channel_icon_change,
    :thread_starter_message
  ]

  @doc """
  Whether Discord lets a message of this type be deleted. Six system types cannot be; an
  `:auto_moderation_action` needs `MANAGE_MESSAGES`, like another user's message.

      iex> EDA.Message.deletable?(%EDA.Message{type: :thread_starter_message})
      false
  """
  @spec deletable?(t()) :: boolean()
  def deletable?(%__MODULE__{type: type}), do: type not in @undeletable

  @doc """
  What Discord's content scanning flagged in the message: any of `:explicit`, `:gore` and
  `:self_harm`, or `[]`. Attachments, embeds, the media of components and forwarded messages
  are all read.

  Scanning can finish after the message is sent. The message a bot receives, or gets back
  from sending one, may carry no flag yet, and the result then arrives in a `MESSAGE_UPDATE`:
  a bot that reposts what users upload should check both, and remove its repost when a flag
  appears.

      def handle_event({:MESSAGE_UPDATE, message}) do
        if message.author.id == EDA.Cache.me().id and EDA.Message.flagged?(message),
          do: EDA.Message.delete(message)
      end

      iex> message = %EDA.Message{
      ...>   attachments: [%EDA.Attachment{flags: 16}],
      ...>   embeds: [%EDA.Embed{flags: 64}]
      ...> }
      iex> EDA.Message.content_flags(message)
      [:explicit, :gore]
  """
  @spec content_flags(t()) :: [:explicit | :gore | :self_harm]
  def content_flags(%__MODULE__{} = message) do
    found =
      Enum.flat_map(message.attachments || [], &EDA.Attachment.content_flags/1) ++
        Enum.flat_map(message.embeds || [], &embed_content_flags/1) ++
        component_content_flags(message.components) ++
        Enum.flat_map(message.message_snapshots || [], &content_flags/1)

    Enum.filter([:explicit, :gore, :self_harm], &(&1 in found))
  end

  @doc """
  Whether Discord's content scanning flagged anything in the message. See `content_flags/1`
  for what is read, and when the flags arrive.

      iex> EDA.Message.flagged?(%EDA.Message{attachments: [%EDA.Attachment{flags: 8}]})
      false
  """
  @spec flagged?(t()) :: boolean()
  def flagged?(%__MODULE__{} = message), do: content_flags(message) != []

  # A `:components` embed holds its media in components.
  defp embed_content_flags(%EDA.Embed{} = embed),
    do: EDA.Embed.content_flags(embed) ++ component_content_flags(embed.components)

  defp embed_content_flags(_embed), do: []

  defp component_content_flags(components) when is_list(components),
    do: Enum.flat_map(components, &component_content_flags/1)

  defp component_content_flags(%EDA.Component.Media{} = media),
    do: EDA.Component.Media.content_flags(media)

  defp component_content_flags(%EDA.Component.Thumbnail{media: media}),
    do: component_content_flags(media)

  defp component_content_flags(%EDA.Component.File{file: media}),
    do: component_content_flags(media)

  defp component_content_flags(%EDA.Component.MediaGallery{items: items}),
    do: Enum.flat_map(items || [], &component_content_flags(&1.media))

  defp component_content_flags(%EDA.Component.Section{components: children, accessory: accessory}),
    do: component_content_flags(children) ++ component_content_flags(accessory)

  defp component_content_flags(%{components: children}) when is_list(children),
    do: component_content_flags(children)

  defp component_content_flags(_other), do: []

  @doc """
  The content with its mentions written out as Discord shows them: `@name` for users (their
  nickname in a guild), `@role` for roles and `#channel` for channels, read from the message
  and the cache. A mention EDA cannot name stays as it is.
  """
  @spec clean_content(t()) :: String.t()
  def clean_content(%__MODULE__{content: nil}), do: ""

  def clean_content(%__MODULE__{content: content} = message) do
    Regex.replace(~r/<(@!?|@&|#)(\d+)>/, content, fn whole, kind, id ->
      case mention_name(message, kind, id) do
        nil -> whole
        name -> name
      end
    end)
  end

  defp mention_name(message, kind, id) when kind in ["@", "@!"] do
    case Enum.find(message.mentions || [], &(&1.id == id)) do
      %EDA.User{member: %EDA.Member{nick: nick}} when is_binary(nick) -> "@" <> nick
      %EDA.User{} = user -> "@" <> EDA.User.display_name(user)
      nil -> nil
    end
  end

  defp mention_name(%__MODULE__{guild_id: guild_id}, "@&", id) when is_binary(guild_id) do
    case EDA.Cache.Role.get(guild_id, id) do
      %EDA.Role{name: name} when is_binary(name) -> "@" <> name
      _ -> nil
    end
  end

  defp mention_name(message, "#", id) do
    case Enum.find(message.mention_channels || [], &(&1.id == id)) || EDA.Cache.get_channel(id) do
      %{name: name} when is_binary(name) -> "#" <> name
      %{"name" => name} when is_binary(name) -> "#" <> name
      _ -> nil
    end
  end

  defp mention_name(_message, _kind, _id), do: nil

  # ── Entity Manager ──

  use EDA.Entity

  @doc """
  Fetches a message by channel ID and message ID. No cache (messages are not cached).
  """
  @spec fetch_message(String.t() | integer(), String.t() | integer()) ::
          {:ok, t()} | {:error, term()}
  def fetch_message(channel_id, message_id) do
    EDA.API.Message.get(channel_id, message_id) |> parse_response()
  end

  @doc """
  Edits a message. Accepts a raw payload map or a keyword list of options.

  The keyword form supports everything `EDA.API.Message.edit/3` does, including `:files`
  and `:attachments`.

  ## Attachments are replaced, not merged

  Discord deletes any attachment missing from the `attachments` array, so uploading a file
  to a message that already has some wipes them unless they are named. Since the struct
  already carries them, `attachments: :keep` says "everything this message has now", with
  no extra request:

      EDA.Message.edit(message,
        content: "one more",
        attachments: :keep,
        files: [EDA.File.from_path("extra.png")]
      )

  Pass a list instead to keep only part of them, or to change what an attachment says —
  see `EDA.Attachment.keep/2`:

      EDA.Message.edit(message,
        attachments: [EDA.Attachment.keep(hd(message.attachments), is_spoiler: true)]
      )
  """
  @spec edit(t(), map() | keyword()) :: {:ok, t()} | {:error, term()}
  def edit(message, payload)

  def edit(%__MODULE__{channel_id: cid, id: mid}, payload) when is_map(payload) do
    EDA.API.Message.edit(cid, mid, payload) |> parse_response()
  end

  def edit(%__MODULE__{channel_id: cid, id: mid} = message, opts) when is_list(opts) do
    EDA.API.Message.edit(cid, mid, resolve_keep(opts, message)) |> parse_response()
  end

  # `attachments: :keep` is shorthand for the attachments the struct already holds. An empty
  # array would delete them all, so a message with none drops the key entirely.
  defp resolve_keep(opts, %__MODULE__{attachments: attachments}) do
    case Keyword.fetch(opts, :attachments) do
      {:ok, :keep} when attachments in [nil, []] ->
        Keyword.delete(opts, :attachments)

      {:ok, :keep} ->
        Keyword.put(opts, :attachments, Enum.map(attachments, &EDA.Attachment.keep/1))

      _ ->
        opts
    end
  end

  @doc """
  Searches a guild's message history, returning structs.

  Takes the same options as `EDA.API.Message.search/2`, and flattens the nesting that
  endpoint returns:

      {:ok, found} = EDA.Message.search(guild_id, content: "deploy", has: [:link])

      found.total_results   #=> 1034 (approximate, see below)
      found.results         #=> [%EDA.Message{}, ...] — the matches themselves
      found.groups          #=> [[%EDA.Message{}], ...] — each match with its neighbours
      found.indexing?       #=> false

  `:results` is what you almost always want. `:groups` keeps the surrounding messages
  Discord sends for context; a group is usually one message, but that is not promised, and
  the match inside it is the one `:results` picked.

  `:total_results` is Discord's own count and is approximate while messages are being
  created or deleted. `:indexing?` is true while Discord is still walking the guild's older
  history, which means more results may appear later for the same query.

  Requires `READ_MESSAGE_HISTORY` and the `MESSAGE_CONTENT` intent. A guild that is not
  indexed yet answers `{:error, {:index_pending, retry_after_seconds}}`.
  """
  @spec search(String.t() | integer(), keyword()) ::
          {:ok,
           %{results: [t()], groups: [[t()]], total_results: integer(), indexing?: boolean()}}
          | {:error, term()}
  def search(guild_id, opts \\ []) do
    case EDA.API.Message.search(guild_id, opts) do
      {:ok, body} when is_map(body) -> {:ok, parse_search(body)}
      {:error, _} = err -> err
    end
  end

  defp parse_search(body) do
    raw_groups =
      body
      |> Map.get("messages", [])
      |> Enum.map(&as_group/1)

    %{
      results: Enum.map(raw_groups, &(&1 |> pick_hit() |> from_raw())),
      groups: Enum.map(raw_groups, fn group -> Enum.map(group, &from_raw/1) end),
      total_results: body["total_results"] || 0,
      indexing?: body["doing_deep_historical_index"] == true
    }
  end

  # Discord nests each result in a context group; a bare map would still parse.
  defp as_group(group) when is_list(group), do: group
  defp as_group(raw) when is_map(raw), do: [raw]

  # `hit` marks the match inside its group. It is not a field of a message object, so
  # `from_raw/1` drops it — the choice has to be made on the raw map, before parsing.
  defp pick_hit([single]), do: single
  defp pick_hit(group), do: Enum.find(group, &(&1["hit"] == true)) || List.first(group)

  @doc """
  Deletes a message.

  Discord does not record a message a bot deletes in the audit log, so there is no reason to
  give: a `:reason` is accepted and sent, and has no effect. A bulk delete is recorded, and
  takes one.
  """
  @spec delete(t(), keyword()) :: :ok | {:error, term()}
  def delete(message, opts \\ [])

  def delete(%__MODULE__{channel_id: cid, id: mid}, opts) do
    EDA.API.Message.delete(cid, mid, opts)
  end

  @doc """
  Pins a message in its channel.

  ## Options

  - `:reason` - Audit log reason
  """
  @spec pin(t(), keyword()) :: :ok | {:error, term()}
  def pin(%__MODULE__{channel_id: cid, id: mid}, opts \\ []) do
    EDA.API.Message.pin(cid, mid, opts)
  end

  @doc """
  Publishes a message from an announcement channel to every channel following it, and returns it
  updated. See `EDA.API.Message.crosspost/2` for the permissions.
  """
  @spec crosspost(t()) :: {:ok, t()} | {:error, term()}
  def crosspost(%__MODULE__{channel_id: cid, id: mid}) do
    case EDA.API.Message.crosspost(cid, mid) do
      {:ok, raw} -> {:ok, from_raw(raw)}
      error -> error
    end
  end

  @doc """
  Unpins a message from its channel.

  ## Options

  - `:reason` - Audit log reason
  """
  @spec unpin(t(), keyword()) :: :ok | {:error, term()}
  def unpin(%__MODULE__{channel_id: cid, id: mid}, opts \\ []) do
    EDA.API.Message.unpin(cid, mid, opts)
  end

  @doc """
  Adds a reaction to a message.

  The `emoji` parameter accepts a string (`"👍"` or `"name:id"`) or an `EDA.Emoji` struct.
  """
  @spec react(t(), String.t() | EDA.Emoji.t()) :: :ok | {:error, term()}
  def react(%__MODULE__{channel_id: cid, id: mid}, emoji) do
    EDA.API.Reaction.create(cid, mid, emoji)
  end

  @doc """
  Replies to a message. Returns a `%EDA.Message{}` struct.
  """
  @spec reply(t(), String.t() | map() | keyword()) :: {:ok, t()} | {:error, term()}
  def reply(%__MODULE__{channel_id: cid, id: mid}, content) when is_binary(content) do
    payload = %{content: content, message_reference: %{message_id: mid}}

    case EDA.API.Message.create(cid, payload) do
      {:ok, raw} when is_map(raw) -> {:ok, from_raw(raw)}
      {:error, _} = err -> err
    end
  end

  def reply(%__MODULE__{channel_id: cid, id: mid}, payload) when is_map(payload) do
    payload = Map.put(payload, :message_reference, %{message_id: mid})

    case EDA.API.Message.create(cid, payload) do
      {:ok, raw} when is_map(raw) -> {:ok, from_raw(raw)}
      {:error, _} = err -> err
    end
  end

  @doc """
  Applies a changeset to a message. No-op if the changeset has no changes.
  """
  @spec apply_changeset(Changeset.t(), keyword()) :: {:ok, t()} | {:error, term()}
  def apply_changeset(changeset, opts \\ [])

  def apply_changeset(%Changeset{module: __MODULE__, entity: entity} = cs, _opts) do
    if Changeset.changed?(cs) do
      edit(entity, Changeset.changes(cs))
    else
      {:ok, entity}
    end
  end

  @doc """
  Lists one page of a channel's messages, newest first. Takes the options of
  `EDA.API.Message.list/2`: `:before`, `:after`, `:around`, `:limit` (1–100).
  """
  @spec list(EDA.Channel.t() | String.t() | integer(), keyword()) ::
          {:ok, [t()]} | {:error, term()}
  def list(channel, opts \\ []),
    do: EDA.API.Message.list(channel_id(channel), opts) |> parse_messages()

  @doc """
  Fetches up to `limit` messages (or `:infinity`), paging past Discord's 100 per request.
  Takes `:before`, `:after` or `:around`.
  """
  @spec history(EDA.Channel.t() | String.t() | integer(), pos_integer() | :infinity, keyword()) ::
          {:ok, [t()]} | {:error, term()}
  def history(channel, limit, opts \\ []),
    do: EDA.API.Message.history(channel_id(channel), limit, opts) |> parse_messages()

  @doc """
  A lazy stream of a channel's messages, page by page. Takes `:before`, `:after` and
  `:per_page`.

      EDA.Message.stream(channel_id) |> Enum.find(&(&1.author.id == user_id))
  """
  @spec stream(EDA.Channel.t() | String.t() | integer(), keyword()) :: Enumerable.t()
  def stream(channel, opts \\ []),
    do: channel |> channel_id() |> EDA.API.Message.stream(opts) |> Stream.map(&from_raw/1)

  @doc "A channel's pinned messages, paging automatically. Takes `:limit`."
  @spec pinned(EDA.Channel.t() | String.t() | integer(), keyword()) ::
          {:ok, [t()]} | {:error, term()}
  def pinned(channel, opts \\ []),
    do: EDA.API.Message.pinned(channel_id(channel), opts) |> parse_messages()

  @doc """
  One page of a channel's pins, each with when it was pinned. Takes `:before` (a `DateTime` or
  an ISO 8601 string: the `pinned_at` of the last pin of the previous page) and `:limit`.
  """
  @spec pins(EDA.Channel.t() | String.t() | integer(), keyword()) ::
          {:ok, %{items: [%{pinned_at: DateTime.t() | nil, message: t()}], has_more: boolean()}}
          | {:error, term()}
  def pins(channel, opts \\ []) do
    opts =
      case opts[:before] do
        %DateTime{} = before -> Keyword.put(opts, :before, DateTime.to_iso8601(before))
        _ -> opts
      end

    case EDA.API.Message.pins(channel_id(channel), opts) do
      {:ok, %{"items" => items} = page} ->
        pins =
          Enum.map(items, fn pin ->
            %{
              pinned_at: EDA.Timestamp.parse(pin["pinned_at"]),
              message: from_raw(pin["message"])
            }
          end)

        {:ok, %{items: pins, has_more: page["has_more"] == true}}

      {:error, _} = err ->
        err
    end
  end

  @doc """
  Forwards the message to another channel, returning the forward: a message whose
  `message_reference` has `type: :forward` and whose `message_snapshots` hold the original.
  """
  @spec forward(t(), EDA.Channel.t() | String.t() | integer()) :: {:ok, t()} | {:error, term()}
  def forward(%__MODULE__{channel_id: cid, id: mid}, target),
    do: EDA.API.Message.forward(channel_id(target), cid, mid) |> parse_response()

  defp channel_id(%EDA.Channel{id: id}), do: id
  defp channel_id(id), do: id

  defp parse_messages({:ok, list}) when is_list(list), do: {:ok, Enum.map(list, &from_raw/1)}
  defp parse_messages({:error, _} = err), do: err
end
