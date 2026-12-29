defmodule EDA.HTTP.Bucket do
  @moduledoc """
  Computes rate limit bucket keys from HTTP method and path.

  Discord rate limits are per-route, but some routes share buckets based on
  "major parameters" (guild_id, channel_id, webhook_id). This module
  normalizes paths so that requests to the same bucket get the same key.

  ## Rules

  - Guild ID, channel ID, and webhook ID are preserved (major parameters)
  - Other snowflake IDs are replaced with `:id`
  - `DELETE` on message endpoints gets a `DELETE:` prefix (separate bucket)

  `split/1` takes such a key apart again, into the route and its major parameter: the rate
  limiter learns Discord's name for a limit per route, and counts per major parameter.
  """

  @doc """
  Computes a bucket key for the given HTTP method and API path.

  ## Examples

      iex> EDA.HTTP.Bucket.key(:get, "/guilds/111111111111111111/bans/222222222222222222")
      "/guilds/111111111111111111/bans/:id"

      iex> EDA.HTTP.Bucket.key(:delete, "/channels/333333333333333333/messages/444444444444444444")
      "DELETE:/channels/333333333333333333/messages/:id"

  """
  @spec key(atom(), String.t()) :: String.t()
  def key(method, path) do
    # Strip query string
    path = path |> String.split("?") |> hd()

    segments = String.split(path, "/")
    normalized = normalize_segments(segments, [])
    result = Enum.join(normalized, "/")

    if method == :delete and String.contains?(result, "/messages/") do
      "DELETE:" <> result
    else
      result
    end
  end

  @doc """
  Splits a bucket key into its route, with the major parameter masked, and that parameter.

  Discord names a route's limit with a hash, the same for every channel, guild or webhook the
  route is called on, and counts each of them apart. The limiter therefore learns a hash per
  route, and keeps a count per hash and major parameter. A webhook's token is part of its
  major parameter; a route without one gives `""`.

  ## Examples

      iex> EDA.HTTP.Bucket.split("/channels/789/messages/:id")
      {"/channels/:major/messages/:id", "789"}

      iex> EDA.HTTP.Bucket.split("DELETE:/channels/789/messages/:id")
      {"DELETE:/channels/:major/messages/:id", "789"}

      iex> EDA.HTTP.Bucket.split("/webhooks/111/token/messages/:id")
      {"/webhooks/:major/:token/messages/:id", "111/token"}

      iex> EDA.HTTP.Bucket.split("/users/@me")
      {"/users/@me", ""}

  """
  @spec split(String.t()) :: {String.t(), String.t()}
  def split("DELETE:" <> rest) do
    {route, major} = split(rest)
    {"DELETE:" <> route, major}
  end

  def split("/channels/" <> rest), do: split_major("/channels/", rest)
  def split("/guilds/" <> rest), do: split_major("/guilds/", rest)

  def split("/webhooks/" <> rest) do
    case String.split(rest, "/", parts: 3) do
      [id, token, tail] -> {"/webhooks/:major/:token/" <> tail, id <> "/" <> token}
      [id, token] -> {"/webhooks/:major/:token", id <> "/" <> token}
      [id] -> {"/webhooks/:major", id}
    end
  end

  def split(key) when is_binary(key), do: {key, ""}

  defp split_major(prefix, rest) do
    case :binary.split(rest, "/") do
      [id, tail] -> {prefix <> ":major/" <> tail, id}
      [id] -> {prefix <> ":major", id}
    end
  end

  # Walk segments pairwise: keep the ID after major-parameter prefixes,
  # replace other snowflake-like IDs with :id
  defp normalize_segments([], acc), do: Enum.reverse(acc)

  defp normalize_segments([segment | rest], acc) do
    if snowflake?(segment) do
      case acc do
        # Major parameters — preserve the ID
        ["channels" | _] -> normalize_segments(rest, [segment | acc])
        ["guilds" | _] -> normalize_segments(rest, [segment | acc])
        ["webhooks" | _] -> normalize_segments(rest, [segment | acc])
        # Non-major snowflake — replace
        _ -> normalize_segments(rest, [":id" | acc])
      end
    else
      normalize_segments(rest, [segment | acc])
    end
  end

  defp snowflake?(segment) do
    byte_size(segment) >= 17 and match?({_, ""}, Integer.parse(segment))
  end
end
