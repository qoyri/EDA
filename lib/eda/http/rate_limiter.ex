defmodule EDA.HTTP.RateLimiter do
  @moduledoc """
  Concurrent rate limiter for Discord REST API.

  The GenServer acts as a coordinator — it never executes HTTP requests itself.
  It manages bucket state, a priority queue, and global rate limit tracking.
  Callers block on `GenServer.call` until the coordinator replies `:ok`,
  then execute the HTTP request in their own process (parallel).

  ## Buckets

  Discord names the limit of a route with a hash, in `x-ratelimit-bucket`, and counts it apart
  for each channel, guild or webhook the route is called on. A count is therefore kept per
  hash *and* major parameter: a channel that spends its limit holds back that channel alone.
  Until a route's hash is known, the route itself stands for it.

  A request that has to wait is queued by priority. One waiting on its own limit does not hold
  back those behind it: each is let through as soon as its own bucket allows.

  ## Priority levels

  - `:urgent` (0) — bans, kicks, bulk-ban
  - `:normal` (1) — messages, edits (default)
  - `:low` (2) — reads, gets
  """

  use GenServer

  @global_limit 50
  @global_window_ms 1000
  @max_retries 5
  @sweep_interval_ms 60_000

  defstruct buckets: %{},
            route_to_discord: %{},
            global_remaining: @global_limit,
            global_blocked_until: nil,
            queue: [],
            wake: nil,
            sweep_timer: nil

  # Client API

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, %__MODULE__{}, name: __MODULE__)
  end

  @doc """
  Queues a request and executes `fun` when the rate limit allows.

  The caller blocks until it receives permission, then `fun.()` runs
  in the caller's process. Handles 429 retries automatically.

  ## Options

  - `:priority` — `:urgent`, `:normal` (default), or `:low`
  """
  @spec queue(atom(), String.t(), (-> term()), keyword()) :: term()
  def queue(method, path, fun, opts \\ []) do
    bucket = EDA.HTTP.Bucket.key(method, path)
    priority = priority_value(opts[:priority] || :normal)

    acquire(bucket, priority)
    execute_with_retry(bucket, fun, 0)
  end

  @doc """
  Reports response headers to update bucket state.
  """
  @spec report_headers(String.t(), [{String.t(), String.t()}]) :: :ok
  def report_headers(bucket, headers) do
    GenServer.cast(__MODULE__, {:headers, bucket, headers})
  end

  @doc """
  Reports a 429 rate limit response.
  """
  @spec report_rate_limited(String.t(), integer(), boolean()) :: :ok
  def report_rate_limited(bucket, retry_after_ms, global?) do
    GenServer.cast(__MODULE__, {:rate_limited, bucket, retry_after_ms, global?})
  end

  # Private client helpers

  defp acquire(bucket, priority) do
    GenServer.call(__MODULE__, {:acquire, bucket, priority}, :infinity)
  end

  defp execute_with_retry(_bucket, _fun, retries) when retries >= @max_retries do
    {:error, :max_retries_exceeded}
  end

  defp execute_with_retry(bucket, fun, retries) do
    result = fun.()

    case result do
      {:error, {:rate_limited, retry_after}} ->
        report_rate_limited(bucket, retry_after, false)

        :telemetry.execute(
          [:eda, :rest, :rate_limiter, :rate_limited],
          %{retry_after_ms: retry_after},
          %{bucket: bucket, attempt: retries + 1}
        )

        Process.sleep(retry_after)
        acquire(bucket, 0)
        execute_with_retry(bucket, fun, retries + 1)

      other ->
        other
    end
  end

  defp priority_value(:urgent), do: 0
  defp priority_value(:normal), do: 1
  defp priority_value(:low), do: 2

  # Server Callbacks

  @impl true
  def init(state) do
    schedule_global_reset()
    {:ok, schedule_sweep(state)}
  end

  @impl true
  def handle_call({:acquire, bucket, priority}, from, state) do
    case can_request?(state, bucket_key(state, bucket)) do
      :ok ->
        state = decrement_global(state)

        :telemetry.execute(
          [:eda, :rest, :rate_limiter, :acquire],
          %{queue_depth: length(state.queue)},
          %{bucket: bucket}
        )

        {:reply, :ok, state}

      {:wait, delay} ->
        # The route is kept, not the key it has now: its hash may be learnt while it waits.
        entry = {priority, System.monotonic_time(:millisecond), from, bucket}
        new_queue = insert_by_priority(state.queue, entry)
        state = schedule_process_queue(state, delay)

        :telemetry.execute(
          [:eda, :rest, :rate_limiter, :queued],
          %{queue_depth: length(new_queue), delay_ms: delay},
          %{bucket: bucket}
        )

        {:noreply, %{state | queue: new_queue}}
    end
  end

  @impl true
  def handle_cast({:headers, bucket, headers}, state) do
    remaining = get_header_int(headers, "x-ratelimit-remaining")
    reset_after = get_header_float(headers, "x-ratelimit-reset-after")
    discord_hash = get_header(headers, "x-ratelimit-bucket")

    state =
      if remaining && reset_after do
        apply_rate_limit_headers(state, bucket, remaining, reset_after, discord_hash)
      else
        state
      end

    {:noreply, state}
  end

  def handle_cast({:rate_limited, _bucket, retry_after_ms, true}, state) do
    now = System.monotonic_time(:millisecond)

    {:noreply, %{state | global_blocked_until: now + retry_after_ms}}
  end

  def handle_cast({:rate_limited, bucket, retry_after_ms, false}, state) do
    now = System.monotonic_time(:millisecond)

    bucket_info = %{remaining: 0, reset_at: now + retry_after_ms}
    new_buckets = Map.put(state.buckets, bucket_key(state, bucket), bucket_info)

    {:noreply, %{state | buckets: new_buckets}}
  end

  @impl true
  def handle_info(:reset_global, state) do
    schedule_global_reset()
    {:noreply, %{state | global_remaining: @global_limit}}
  end

  def handle_info(:sweep_buckets, state) do
    {:noreply, state |> sweep(System.monotonic_time(:millisecond)) |> schedule_sweep()}
  end

  def handle_info(:process_queue, state) do
    {:noreply, state |> cancel_wake() |> process_queue()}
  end

  def handle_info(_msg, state), do: {:noreply, state}

  # A count whose window is over says nothing any more. Left in place, there would be one for
  # every channel a bot ever wrote to.
  @doc false
  def sweep(%__MODULE__{} = state, now) do
    live = Map.filter(state.buckets, fn {_key, %{reset_at: reset_at}} -> reset_at > now end)
    %{state | buckets: live}
  end

  # Private server helpers

  defp apply_rate_limit_headers(state, bucket, remaining, reset_after, discord_hash) do
    now = System.monotonic_time(:millisecond)
    reset_at = now + trunc(reset_after * 1000)
    bucket_info = %{remaining: remaining, reset_at: reset_at}

    # The hash is learnt first, so that the count lands under the key later requests look up.
    state =
      if discord_hash do
        {route, _major} = EDA.HTTP.Bucket.split(bucket)
        put_in(state, [Access.key(:route_to_discord), route], discord_hash)
      else
        state
      end

    put_in(state, [Access.key(:buckets), bucket_key(state, bucket)], bucket_info)
  end

  # What a request's count is kept under: the hash Discord gave its route, with the major
  # parameter the request names, or the bucket itself while the hash is not known. The hash
  # alone is the same for every channel, so a count kept under it would be shared by all.
  defp bucket_key(state, bucket) do
    {route, major} = EDA.HTTP.Bucket.split(bucket)

    case state.route_to_discord do
      %{^route => hash} -> {hash, major}
      _ -> bucket
    end
  end

  defp can_request?(state, bucket) do
    now = System.monotonic_time(:millisecond)

    cond do
      state.global_blocked_until && state.global_blocked_until > now ->
        {:wait, state.global_blocked_until - now}

      state.global_remaining <= 0 ->
        {:wait, @global_window_ms}

      bucket_exhausted?(state, bucket, now) ->
        reset_at = get_in(state.buckets, [bucket, :reset_at]) || now + 1000
        {:wait, max(1, reset_at - now)}

      true ->
        :ok
    end
  end

  defp bucket_exhausted?(state, bucket, now) do
    case Map.get(state.buckets, bucket) do
      nil -> false
      %{remaining: remaining, reset_at: reset_at} -> remaining <= 0 and reset_at > now
    end
  end

  defp decrement_global(state) do
    %{state | global_remaining: state.global_remaining - 1}
  end

  defp process_queue(%{queue: []} = state), do: state

  # Every entry is looked at, in priority order: one still held by its own bucket stays queued
  # without holding back those behind it, which wait on other limits or on none.
  defp process_queue(%{queue: queue} = state) do
    {state, waiting, delay} =
      Enum.reduce(queue, {state, [], nil}, fn {_prio, _ts, from, bucket} = entry,
                                              {state, waiting, delay} ->
        case can_request?(state, bucket_key(state, bucket)) do
          :ok ->
            GenServer.reply(from, :ok)
            {decrement_global(state), waiting, delay}

          {:wait, entry_delay} ->
            {state, [entry | waiting], min(entry_delay, delay || entry_delay)}
        end
      end)

    state = %{state | queue: Enum.reverse(waiting)}
    if waiting == [], do: state, else: schedule_process_queue(state, delay)
  end

  defp insert_by_priority(queue, {prio, _, _, _} = entry) do
    {before, after_} = Enum.split_while(queue, fn {p, _, _, _} -> p <= prio end)
    before ++ [entry] ++ after_
  end

  defp schedule_global_reset do
    Process.send_after(self(), :reset_global, @global_window_ms)
  end

  defp schedule_sweep(state) do
    if state.sweep_timer, do: Process.cancel_timer(state.sweep_timer)
    %{state | sweep_timer: Process.send_after(self(), :sweep_buckets, @sweep_interval_ms)}
  end

  # One timer for the whole queue, set for the request that can go soonest. One per queued
  # request, each renewing itself while anything waits, would grow without limit under a
  # request that waits for minutes.
  defp schedule_process_queue(state, delay) do
    delay = max(1, trunc(delay))
    at = System.monotonic_time(:millisecond) + delay

    case state.wake do
      {_ref, wake_at} when wake_at <= at ->
        state

      _ ->
        state = cancel_wake(state)
        %{state | wake: {Process.send_after(self(), :process_queue, delay), at}}
    end
  end

  defp cancel_wake(%{wake: nil} = state), do: state

  defp cancel_wake(%{wake: {ref, _at}} = state) do
    Process.cancel_timer(ref)
    %{state | wake: nil}
  end

  defp get_header(headers, key) do
    case List.keyfind(headers, key, 0) || List.keyfind(headers, String.upcase(key), 0) do
      {_, value} -> value
      nil -> nil
    end
  end

  defp get_header_int(headers, key) do
    case get_header(headers, key) do
      nil -> nil
      val -> String.to_integer(val)
    end
  end

  defp get_header_float(headers, key) do
    case get_header(headers, key) do
      nil -> nil
      val -> String.to_float(val)
    end
  end
end
