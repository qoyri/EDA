defmodule EDA.Guild do
  @moduledoc """
  A Discord guild — a server.

  Every field of Discord's guild object is kept: `features`, the boost level
  (`premium_tier`, `premium_subscription_count`), the images (`icon`, `banner`, `splash`,
  `discovery_splash`), `vanity_url_code`, the system, rules, updates and safety channels, the
  moderation levels, `preferred_locale`, the limits, and more. Enumerations and flags are the
  integers Discord sends.

  ## What only arrives with `GUILD_CREATE`

  `joined_at`, `large`, `member_count`, `channels`, `threads`, `members`, `voice_states`,
  `presences`, `stage_instances`, `guild_scheduled_events` and `soundboard_sounds` come only
  with the guild the gateway sends when the bot joins it or starts up. They describe that moment
  and are `nil` on a guild read from the cache or the REST API: the cache keeps each of them in
  its own table, up to date — `EDA.Cache.channels_for_guild/1`, `EDA.Cache.members/1`,
  `EDA.Cache.voice_states/1`, `EDA.Cache.presences/1`.

  `roles`, `emojis` and `stickers` are part of the guild object, and `fetch/1` reads the roles
  from their own cache, so they are current.
  """
  use EDA.Event.Access

  @premium_tiers %{0 => :none, 1 => :tier_1, 2 => :tier_2, 3 => :tier_3}

  @nsfw_levels %{0 => :default, 1 => :explicit, 2 => :safe, 3 => :age_restricted}

  @mfa_levels %{0 => :none, 1 => :elevated}

  @content_filters %{0 => :disabled, 1 => :members_without_roles, 2 => :all_members}

  @notification_levels %{0 => :all_messages, 1 => :only_mentions}

  @verification_levels %{0 => :none, 1 => :low, 2 => :medium, 3 => :high, 4 => :very_high}

  # There is one guild struct per guild, so a map past its compact form costs nothing held in
  # bulk; its fields stay flat, as Discord sends them. The limit matters for what the cache holds by the
  # thousand; see test/eda/cached_struct_size_test.exs.
  # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
  defstruct [
    :id,
    :name,
    :icon,
    :icon_hash,
    :splash,
    :discovery_splash,
    :banner,
    :description,
    :owner,
    :owner_id,
    :permissions,
    :features,
    :premium_tier,
    :premium_subscription_count,
    :premium_progress_bar_enabled,
    :vanity_url_code,
    :preferred_locale,
    :verification_level,
    :default_message_notifications,
    :explicit_content_filter,
    :mfa_level,
    :nsfw_level,
    :afk_channel_id,
    :afk_timeout,
    :widget_enabled,
    :widget_channel_id,
    :system_channel_id,
    :system_channel_flags,
    :rules_channel_id,
    :public_updates_channel_id,
    :safety_alerts_channel_id,
    :application_id,
    :max_presences,
    :max_members,
    :max_video_channel_users,
    :max_stage_video_channel_users,
    :approximate_member_count,
    :approximate_presence_count,
    :welcome_screen,
    :incidents_data,
    :roles,
    :emojis,
    :stickers,
    :joined_at,
    :large,
    :unavailable,
    :member_count,
    :channels,
    :threads,
    :members,
    :voice_states,
    :presences,
    :stage_instances,
    :guild_scheduled_events,
    :soundboard_sounds
  ]

  @type t :: %__MODULE__{
          id: String.t() | nil,
          name: String.t() | nil,
          icon: String.t() | nil,
          icon_hash: String.t() | nil,
          splash: String.t() | nil,
          discovery_splash: String.t() | nil,
          banner: String.t() | nil,
          description: String.t() | nil,
          owner: boolean() | nil,
          owner_id: String.t() | nil,
          permissions: String.t() | nil,
          features: [String.t()] | nil,
          premium_tier: :none | :tier_1 | :tier_2 | :tier_3 | integer() | nil,
          premium_subscription_count: non_neg_integer() | nil,
          premium_progress_bar_enabled: boolean() | nil,
          vanity_url_code: String.t() | nil,
          preferred_locale: String.t() | nil,
          verification_level: :none | :low | :medium | :high | :very_high | integer() | nil,
          default_message_notifications: :all_messages | :only_mentions | integer() | nil,
          explicit_content_filter:
            :disabled | :members_without_roles | :all_members | integer() | nil,
          mfa_level: :none | :elevated | integer() | nil,
          nsfw_level: :default | :explicit | :safe | :age_restricted | integer() | nil,
          afk_channel_id: String.t() | nil,
          afk_timeout: non_neg_integer() | nil,
          widget_enabled: boolean() | nil,
          widget_channel_id: String.t() | nil,
          system_channel_id: String.t() | nil,
          system_channel_flags: non_neg_integer() | nil,
          rules_channel_id: String.t() | nil,
          public_updates_channel_id: String.t() | nil,
          safety_alerts_channel_id: String.t() | nil,
          application_id: String.t() | nil,
          max_presences: non_neg_integer() | nil,
          max_members: non_neg_integer() | nil,
          max_video_channel_users: non_neg_integer() | nil,
          max_stage_video_channel_users: non_neg_integer() | nil,
          approximate_member_count: non_neg_integer() | nil,
          approximate_presence_count: non_neg_integer() | nil,
          welcome_screen: EDA.Guild.WelcomeScreen.t() | nil,
          incidents_data: EDA.Guild.IncidentsData.t() | nil,
          roles: [EDA.Role.t()] | nil,
          emojis: [EDA.Emoji.t()] | nil,
          stickers: [EDA.Sticker.t()] | nil,
          joined_at: DateTime.t() | nil,
          large: boolean() | nil,
          unavailable: boolean() | nil,
          member_count: non_neg_integer() | nil,
          channels: [EDA.Channel.t()] | nil,
          threads: [EDA.Channel.t()] | nil,
          members: [EDA.Member.t()] | nil,
          voice_states: [EDA.VoiceState.t()] | nil,
          presences: [EDA.Event.PresenceUpdate.t()] | nil,
          stage_instances: [EDA.StageInstance.t()] | nil,
          guild_scheduled_events: [EDA.ScheduledEvent.t()] | nil,
          soundboard_sounds: [EDA.SoundboardSound.t()] | nil
        }

  @spec from_raw(map()) :: t()
  def from_raw(%__MODULE__{} = parsed), do: parsed

  def from_raw(raw) when is_map(raw) do
    %__MODULE__{
      id: :maps.get("id", raw, nil),
      name: :maps.get("name", raw, nil),
      icon: :maps.get("icon", raw, nil),
      icon_hash: :maps.get("icon_hash", raw, nil),
      splash: :maps.get("splash", raw, nil),
      discovery_splash: :maps.get("discovery_splash", raw, nil),
      banner: :maps.get("banner", raw, nil),
      description: :maps.get("description", raw, nil),
      owner: :maps.get("owner", raw, nil),
      owner_id: :maps.get("owner_id", raw, nil),
      permissions: :maps.get("permissions", raw, nil),
      features: :maps.get("features", raw, nil),
      premium_tier: EDA.Enum.name(@premium_tiers, :maps.get("premium_tier", raw, nil)),
      premium_subscription_count: :maps.get("premium_subscription_count", raw, nil),
      premium_progress_bar_enabled: :maps.get("premium_progress_bar_enabled", raw, nil),
      vanity_url_code: :maps.get("vanity_url_code", raw, nil),
      # The partial guild of an interaction names it `locale`.
      preferred_locale: :maps.get("preferred_locale", raw, nil) || :maps.get("locale", raw, nil),
      verification_level:
        EDA.Enum.name(@verification_levels, :maps.get("verification_level", raw, nil)),
      default_message_notifications:
        EDA.Enum.name(@notification_levels, :maps.get("default_message_notifications", raw, nil)),
      explicit_content_filter:
        EDA.Enum.name(@content_filters, :maps.get("explicit_content_filter", raw, nil)),
      mfa_level: EDA.Enum.name(@mfa_levels, :maps.get("mfa_level", raw, nil)),
      nsfw_level: EDA.Enum.name(@nsfw_levels, :maps.get("nsfw_level", raw, nil)),
      afk_channel_id: :maps.get("afk_channel_id", raw, nil),
      afk_timeout: :maps.get("afk_timeout", raw, nil),
      widget_enabled: :maps.get("widget_enabled", raw, nil),
      widget_channel_id: :maps.get("widget_channel_id", raw, nil),
      system_channel_id: :maps.get("system_channel_id", raw, nil),
      system_channel_flags: :maps.get("system_channel_flags", raw, nil),
      rules_channel_id: :maps.get("rules_channel_id", raw, nil),
      public_updates_channel_id: :maps.get("public_updates_channel_id", raw, nil),
      safety_alerts_channel_id: :maps.get("safety_alerts_channel_id", raw, nil),
      application_id: :maps.get("application_id", raw, nil),
      max_presences: :maps.get("max_presences", raw, nil),
      max_members: :maps.get("max_members", raw, nil),
      max_video_channel_users: :maps.get("max_video_channel_users", raw, nil),
      max_stage_video_channel_users: :maps.get("max_stage_video_channel_users", raw, nil),
      approximate_member_count: :maps.get("approximate_member_count", raw, nil),
      approximate_presence_count: :maps.get("approximate_presence_count", raw, nil),
      welcome_screen: EDA.Guild.WelcomeScreen.from_raw(:maps.get("welcome_screen", raw, nil)),
      incidents_data: EDA.Guild.IncidentsData.from_raw(:maps.get("incidents_data", raw, nil)),
      roles:
        parse_list(
          :maps.get("roles", raw, nil),
          &%{EDA.Role.from_raw(&1) | guild_id: :maps.get("id", raw, nil)}
        ),
      emojis: parse_list(:maps.get("emojis", raw, nil), &EDA.Emoji.from_raw/1),
      stickers: parse_list(:maps.get("stickers", raw, nil), &EDA.Sticker.from_raw/1),
      joined_at: EDA.Timestamp.parse(:maps.get("joined_at", raw, nil)),
      large: :maps.get("large", raw, nil),
      unavailable: :maps.get("unavailable", raw, nil),
      member_count: :maps.get("member_count", raw, nil),
      channels: parse_list(:maps.get("channels", raw, nil), &EDA.Channel.from_raw/1),
      threads: parse_list(:maps.get("threads", raw, nil), &EDA.Channel.from_raw/1),
      members: parse_list(:maps.get("members", raw, nil), &EDA.Member.from_raw/1),
      voice_states: parse_list(:maps.get("voice_states", raw, nil), &EDA.VoiceState.from_raw/1),
      presences:
        parse_list(
          :maps.get("presences", raw, nil),
          &parse_presence(&1, :maps.get("id", raw, nil))
        ),
      stage_instances:
        parse_list(:maps.get("stage_instances", raw, nil), &EDA.StageInstance.from_raw/1),
      guild_scheduled_events:
        parse_list(:maps.get("guild_scheduled_events", raw, nil), &EDA.ScheduledEvent.from_raw/1),
      soundboard_sounds:
        parse_list(:maps.get("soundboard_sounds", raw, nil), &EDA.SoundboardSound.from_raw/1)
    }
  end

  @doc false
  # What GUILD_CREATE carries besides the guild object, and the cache keeps elsewhere.
  def gateway_lists,
    do: ~w(channels threads members voice_states presences stage_instances
           guild_scheduled_events soundboard_sounds)

  # A guild always has @everyone, so no role at all means the role cache is off: say nil rather
  # than an empty list.
  defp with_cached_roles(guild, guild_id) do
    case EDA.Cache.roles(guild_id) do
      [] -> guild
      roles -> %{guild | roles: roles}
    end
  end

  # A guild's presences leave out the guild_id every PRESENCE_UPDATE carries.
  defp parse_presence(raw, guild_id),
    do: EDA.Event.PresenceUpdate.from_raw(Map.put_new(raw, "guild_id", guild_id))

  defp parse_list(nil, _parse), do: nil
  defp parse_list(list, parse) when is_list(list), do: Enum.map(list, parse)

  @doc """
  Which notices the system channel leaves out, from `system_channel_flags`, as
  `EDA.Guild.SystemChannelFlags` names them. Accepts a struct or a raw map, and gives `[]` when
  Discord sent none.

      iex> EDA.Guild.system_channel_flags(%EDA.Guild{system_channel_flags: 3})
      [:suppress_join_notifications, :suppress_premium_subscriptions]
  """
  @spec system_channel_flags(t() | map()) :: [EDA.Guild.SystemChannelFlags.flag()]
  def system_channel_flags(%__MODULE__{system_channel_flags: flags}),
    do: EDA.Guild.SystemChannelFlags.to_list(flags)

  def system_channel_flags(%{"system_channel_flags" => flags}),
    do: EDA.Guild.SystemChannelFlags.to_list(flags)

  def system_channel_flags(_), do: []

  @doc """
  Whether `system_channel_flags` carries a flag.

      iex> EDA.Guild.system_channel_flag?(%EDA.Guild{system_channel_flags: 3}, :suppress_join_notifications)
      true
  """
  @spec system_channel_flag?(t() | map(), EDA.Guild.SystemChannelFlags.flag()) :: boolean()
  def system_channel_flag?(%__MODULE__{system_channel_flags: flags}, flag),
    do: EDA.Guild.SystemChannelFlags.has?(flags, flag)

  def system_channel_flag?(%{"system_channel_flags" => flags}, flag),
    do: EDA.Guild.SystemChannelFlags.has?(flags, flag)

  def system_channel_flag?(_, _flag), do: false

  # ── Features and limits ──

  @doc """
  Whether the guild has a feature, by Discord's name as an atom or a string.

      iex> EDA.Guild.feature?(%EDA.Guild{features: ["COMMUNITY", "NEWS"]}, :community)
      true
      iex> EDA.Guild.feature?(%EDA.Guild{features: ["COMMUNITY"]}, "VANITY_URL")
      false
  """
  @spec feature?(t(), atom() | String.t()) :: boolean()
  def feature?(%__MODULE__{features: features}, feature) when is_atom(feature),
    do: feature?(%__MODULE__{features: features}, feature |> Atom.to_string() |> String.upcase())

  def feature?(%__MODULE__{features: features}, feature) when is_binary(feature),
    do: feature in (features || [])

  @tier_limits %{
    none: %{file: 10, bitrate: 96_000, emojis: 50, stickers: 5},
    tier_1: %{file: 10, bitrate: 128_000, emojis: 100, stickers: 15},
    tier_2: %{file: 50, bitrate: 256_000, emojis: 150, stickers: 30},
    tier_3: %{file: 100, bitrate: 384_000, emojis: 250, stickers: 60}
  }

  @doc """
  The largest file members can upload, in bytes: 10 MiB, then 50 MiB at boost level 2 and
  100 MiB at level 3. A user's Nitro can raise their own limit; an interaction carries the
  exact one as `attachment_size_limit`.

      iex> EDA.Guild.max_file_size(%EDA.Guild{premium_tier: :tier_2})
      52_428_800
  """
  @spec max_file_size(t()) :: pos_integer()
  def max_file_size(%__MODULE__{} = guild), do: limit(guild, :file) * 1024 * 1024

  @doc """
  The highest bitrate a voice channel can be set to, in bits per second: 96 kbps, then 128,
  256 and 384 by boost level, or 384 with the `VIP_REGIONS` feature.
  """
  @spec max_bitrate(t()) :: pos_integer()
  def max_bitrate(%__MODULE__{} = guild) do
    if feature?(guild, :vip_regions), do: 384_000, else: limit(guild, :bitrate)
  end

  @doc """
  How many custom emojis the guild can have, of each kind (static and animated): 50, then 100,
  150 and 250 by boost level, and at least 200 with the `MORE_EMOJI` feature.
  """
  @spec max_emojis(t()) :: pos_integer()
  def max_emojis(%__MODULE__{} = guild) do
    if feature?(guild, :more_emoji),
      do: max(200, limit(guild, :emojis)),
      else: limit(guild, :emojis)
  end

  @doc """
  How many stickers the guild can have: 5, then 15, 30 and 60 by boost level, or 60 with the
  `MORE_STICKERS` feature.
  """
  @spec max_stickers(t()) :: pos_integer()
  def max_stickers(%__MODULE__{} = guild) do
    if feature?(guild, :more_stickers), do: 60, else: limit(guild, :stickers)
  end

  defp limit(%__MODULE__{premium_tier: tier}, key),
    do: Map.get(@tier_limits, tier, @tier_limits.none) |> Map.fetch!(key)

  # ── Roles and the bot ──

  @doc """
  The guild's `@everyone` role, whose id is the guild's: from the guild's `roles`, else the
  role cache.
  """
  @spec everyone_role(t() | String.t()) :: EDA.Role.t() | nil
  def everyone_role(%__MODULE__{id: id, roles: roles}) when is_list(roles),
    do: Enum.find(roles, &(&1.id == id)) || everyone_role(id)

  def everyone_role(%__MODULE__{id: id}), do: everyone_role(id)

  def everyone_role(guild_id) when is_binary(guild_id) do
    case EDA.Cache.Role.get(guild_id, guild_id) do
      nil -> nil
      role -> role
    end
  end

  @doc """
  The guild's roles, highest first as Discord orders them: from the guild's `roles`, else the
  role cache.
  """
  @spec sorted_roles(t() | String.t()) :: [EDA.Role.t()]
  def sorted_roles(%__MODULE__{roles: roles}) when is_list(roles),
    do: Enum.sort_by(roles, &EDA.Role.rank/1, :desc)

  def sorted_roles(%__MODULE__{id: id}), do: sorted_roles(id)

  def sorted_roles(guild_id) when is_binary(guild_id) do
    guild_id
    |> EDA.Cache.roles()
    |> Enum.sort_by(&EDA.Role.rank/1, :desc)
  end

  @doc "The bot's own member in the guild, from the cache, or `nil`."
  @spec me(t() | String.t()) :: EDA.Member.t() | nil
  def me(%__MODULE__{id: id}), do: me(id)
  def me(guild_id) when is_binary(guild_id), do: EDA.Member.bot_member(guild_id)

  # ── Entity Manager ──

  use EDA.Entity

  @doc """
  Fetches a guild by ID. Checks cache first, falls back to REST.

  Accepts a guild struct or a string/integer ID.
  """
  @spec fetch(t() | String.t() | integer()) :: {:ok, t()} | {:error, term()}
  def fetch(%__MODULE__{id: id}), do: fetch(id)

  def fetch(guild_id) do
    case EDA.Cache.get_guild(guild_id) do
      nil -> EDA.API.Guild.get(guild_id) |> parse_response()
      guild -> {:ok, with_cached_roles(guild, guild_id)}
    end
  end

  @doc """
  Fetches a guild by ID. Raises on error.
  """
  @spec fetch!(t() | String.t() | integer()) :: t()
  def fetch!(guild_id) do
    case fetch(guild_id) do
      {:ok, guild} -> guild
      {:error, reason} -> raise "Failed to fetch guild: #{inspect(reason)}"
    end
  end

  @doc """
  Modifies a guild. Accepts a struct or ID, a map of changes, and options.

  ## Options

  - `:reason` - Audit log reason
  """
  @spec modify(t() | String.t() | integer(), map(), keyword()) :: {:ok, t()} | {:error, term()}
  def modify(guild, payload, opts \\ [])
  def modify(%__MODULE__{id: id}, payload, opts), do: modify(id, payload, opts)

  def modify(guild_id, payload, opts) when is_binary(guild_id) or is_integer(guild_id) do
    EDA.API.Guild.modify(guild_id, payload, opts) |> parse_response()
  end

  @doc """
  Applies a changeset to a guild. No-op if the changeset has no changes.

  ## Options

  - `:reason` - Audit log reason
  """
  @spec apply_changeset(Changeset.t(), keyword()) :: {:ok, t()} | {:error, term()}
  def apply_changeset(changeset, opts \\ [])

  def apply_changeset(%Changeset{module: __MODULE__, entity: entity} = cs, opts) do
    if Changeset.changed?(cs) do
      modify(entity, Changeset.changes(cs), opts)
    else
      {:ok, entity}
    end
  end

  @doc """
  Deletes a guild. The bot must be the owner.
  """
  @spec delete(t() | String.t() | integer()) :: :ok | {:error, term()}
  def delete(%__MODULE__{id: id}), do: delete(id)

  def delete(guild_id) do
    EDA.HTTP.Client.delete("/guilds/#{guild_id}") |> parse_response()
  end

  @doc """
  Makes the bot leave a guild. Discord then sends `GUILD_DELETE`. The bot cannot leave a guild
  it owns.
  """
  @spec leave(t() | String.t() | integer()) :: :ok | {:error, term()}
  def leave(%__MODULE__{id: id}), do: leave(id)
  def leave(guild_id), do: EDA.API.User.leave_guild(guild_id)

  @doc """
  Gets channels for a guild, returned as `%EDA.Channel{}` structs.
  """
  @spec channels(t() | String.t() | integer()) :: {:ok, [EDA.Channel.t()]} | {:error, term()}
  def channels(%__MODULE__{id: id}), do: channels(id)

  def channels(guild_id) do
    case EDA.API.Guild.channels(guild_id) do
      {:ok, list} -> {:ok, Enum.map(list, &EDA.Channel.from_raw/1)}
      {:error, _} = err -> err
    end
  end

  @doc """
  Returns the CDN URL for the guild's icon, or `nil` if the guild has no icon.

  An animated icon comes as a GIF unless another format is asked for.

  ## Options

  - `:format` — `:png`, `:jpg`, `:webp`, `:avif` or `:gif`. Defaults to `:gif` when the image
    is animated and `:png` otherwise; `:webp` or `:avif` of an animated image stays animated
    (Discord recommends them for animated images). `:gif` of a still image raises, since
    Discord answers 415
  - `:size` — a power of two from 16 to 4096
  - `:animated` — `false` for the still of an animated image

  ## Examples

      iex> EDA.Guild.icon_url(%EDA.Guild{id: "123", icon: "abc"})
      "https://cdn.discordapp.com/icons/123/abc.png"

      iex> EDA.Guild.icon_url(%EDA.Guild{id: "123", icon: "a_abc"}, format: :webp, size: 64)
      "https://cdn.discordapp.com/icons/123/a_abc.webp?size=64&animated=true"
  """
  @spec icon_url(t(), keyword()) :: String.t() | nil
  def icon_url(guild, opts \\ [])
  def icon_url(%__MODULE__{icon: nil}, _opts), do: nil

  def icon_url(%__MODULE__{id: id, icon: icon}, opts),
    do: EDA.CDN.url("icons/#{id}/#{icon}", EDA.CDN.animated_hash?(icon), opts)

  @doc """
  The URL of the guild's banner, or `nil`. Takes the options of `icon_url/2`.

      iex> EDA.Guild.banner_url(%EDA.Guild{id: "1", banner: "b"}, size: 1024)
      "https://cdn.discordapp.com/banners/1/b.png?size=1024"
  """
  @spec banner_url(t(), keyword()) :: String.t() | nil
  def banner_url(guild, opts \\ [])
  def banner_url(%__MODULE__{banner: nil}, _opts), do: nil

  def banner_url(%__MODULE__{id: id, banner: banner}, opts),
    do: EDA.CDN.url("banners/#{id}/#{banner}", EDA.CDN.animated_hash?(banner), opts)

  @doc """
  The URL of the invite splash, the background of the guild's invite page, or `nil`.
  Takes `:format` and `:size`.

      iex> EDA.Guild.splash_url(%EDA.Guild{id: "1", splash: "s"})
      "https://cdn.discordapp.com/splashes/1/s.png"
  """
  @spec splash_url(t(), keyword()) :: String.t() | nil
  def splash_url(guild, opts \\ [])
  def splash_url(%__MODULE__{splash: nil}, _opts), do: nil

  def splash_url(%__MODULE__{id: id, splash: s}, opts),
    do: EDA.CDN.url("splashes/#{id}/#{s}", false, opts)

  @doc """
  The URL of the discovery splash, shown in Server Discovery, or `nil`. Takes `:format` and
  `:size`.
  """
  @spec discovery_splash_url(t(), keyword()) :: String.t() | nil
  def discovery_splash_url(guild, opts \\ [])
  def discovery_splash_url(%__MODULE__{discovery_splash: nil}, _opts), do: nil

  def discovery_splash_url(%__MODULE__{id: id, discovery_splash: s}, opts),
    do: EDA.CDN.url("discovery-splashes/#{id}/#{s}", false, opts)

  @doc """
  The integer Discord uses for a verification level, from its atom or the integer itself.
  """
  @spec verification_level_value(atom() | integer() | nil) :: integer() | nil
  def verification_level_value(value),
    do: EDA.Enum.value!(@verification_levels, value, "verification level")

  @doc """
  The integer Discord uses for a notification level, from its atom or the integer itself.
  """
  @spec default_message_notifications_value(atom() | integer() | nil) :: integer() | nil
  def default_message_notifications_value(value),
    do: EDA.Enum.value!(@notification_levels, value, "notification level")

  @doc """
  The integer Discord uses for a explicit content filter, from its atom or the integer itself.
  """
  @spec explicit_content_filter_value(atom() | integer() | nil) :: integer() | nil
  def explicit_content_filter_value(value),
    do: EDA.Enum.value!(@content_filters, value, "explicit content filter")

  @doc """
  The integer Discord uses for a MFA level, from its atom or the integer itself.
  """
  @spec mfa_level_value(atom() | integer() | nil) :: integer() | nil
  def mfa_level_value(value), do: EDA.Enum.value!(@mfa_levels, value, "MFA level")

  @doc "The guild's integrations: bots, Twitch and YouTube links. Needs `MANAGE_GUILD`."
  @spec integrations(t() | String.t() | integer()) ::
          {:ok, [EDA.Integration.t()]} | {:error, term()}
  def integrations(%__MODULE__{id: id}), do: integrations(id)

  def integrations(guild_id) do
    case EDA.API.Guild.integrations(guild_id) do
      {:ok, list} when is_list(list) ->
        {:ok, Enum.map(list, &%{EDA.Integration.from_raw(&1) | guild_id: to_string(guild_id)})}

      {:error, _} = err ->
        err
    end
  end

  @doc "The guild's welcome screen."
  @spec welcome_screen(t() | String.t() | integer()) ::
          {:ok, EDA.Guild.WelcomeScreen.t()} | {:error, term()}
  def welcome_screen(%__MODULE__{id: id}), do: welcome_screen(id)

  def welcome_screen(guild_id),
    do: EDA.API.Guild.welcome_screen(guild_id) |> parse_with(&EDA.Guild.WelcomeScreen.from_raw/1)

  @doc """
  Changes the welcome screen: `:enabled`, `:description`, `:welcome_channels` (maps or
  `EDA.Guild.WelcomeScreen.Channel` structs).
  """
  @spec modify_welcome_screen(t() | String.t() | integer(), keyword() | map()) ::
          {:ok, EDA.Guild.WelcomeScreen.t()} | {:error, term()}
  def modify_welcome_screen(%__MODULE__{id: id}, opts), do: modify_welcome_screen(id, opts)

  def modify_welcome_screen(guild_id, opts) do
    EDA.API.Guild.modify_welcome_screen(guild_id, opts)
    |> parse_with(&EDA.Guild.WelcomeScreen.from_raw/1)
  end

  @doc """
  Pauses invites or DMs until a time, or resumes them with `nil`: `:invites_disabled_until`,
  `:dms_disabled_until`, as `DateTime`s. Returns the guild's safety actions.
  """
  @spec modify_incident_actions(t() | String.t() | integer(), keyword()) ::
          {:ok, EDA.Guild.IncidentsData.t()} | {:error, term()}
  def modify_incident_actions(%__MODULE__{id: id}, opts), do: modify_incident_actions(id, opts)

  def modify_incident_actions(guild_id, opts) do
    EDA.API.Guild.modify_incident_actions(guild_id, opts)
    |> parse_with(&EDA.Guild.IncidentsData.from_raw/1)
  end

  @doc """
  A guild's public preview, readable without being in it when it is discoverable: its name,
  icon, features, emojis, stickers and approximate counts, as a partial `EDA.Guild`.
  """
  @spec preview(String.t() | integer()) :: {:ok, t()} | {:error, term()}
  def preview(guild_id), do: EDA.API.Guild.preview(guild_id) |> parse_with(&from_raw/1)

  defp parse_with({:ok, raw}, from_raw) when is_map(raw), do: {:ok, from_raw.(raw)}
  defp parse_with({:error, _} = err, _from_raw), do: err
end
