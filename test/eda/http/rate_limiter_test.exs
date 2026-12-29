defmodule EDA.HTTP.RateLimiterTest do
  use ExUnit.Case

  alias EDA.HTTP.RateLimiter

  # The RateLimiter is a single GenServer shared by the whole suite, and its global
  # budget (50 requests per 1s window) is spent by the ~1300 other tests. When it is
  # exhausted, handle_call({:acquire, ..}) takes the {:wait, delay} branch: the caller
  # is queued, the :acquire telemetry never fires, and timing assertions pick up a
  # full window of delay. Every test here assumes a fresh budget, so give it one.
  # Reading the defaults off a fresh struct avoids duplicating @global_limit.
  setup do
    defaults = %RateLimiter{}

    :sys.replace_state(RateLimiter, fn state ->
      %{state | global_remaining: defaults.global_remaining, global_blocked_until: nil}
    end)

    :ok
  end

  describe "queue/4 basic" do
    test "single request executes immediately" do
      result = RateLimiter.queue(:get, "/test/basic", fn -> {:ok, "done"} end)
      assert result == {:ok, "done"}
    end

    test "returns the result of the function" do
      result = RateLimiter.queue(:get, "/test/result", fn -> {:ok, %{"id" => "1"}} end)
      assert result == {:ok, %{"id" => "1"}}
    end
  end

  describe "parallel execution" do
    test "different buckets execute in parallel" do
      parent = self()

      tasks =
        for i <- 1..5 do
          Task.async(fn ->
            RateLimiter.queue(:get, "/channels/#{i}0000000000000000#{i}/messages", fn ->
              send(parent, {:running, i})

              receive do
                :finish -> {:ok, i}
              after
                5_000 -> {:error, :never_released}
              end
            end)
          end)
        end

      # All five are running before any of them has finished: none waits for another.
      for i <- 1..5, do: assert_receive({:running, ^i}, 2_000)

      Enum.each(tasks, &send(&1.pid, :finish))
      assert Enum.sort(Task.await_many(tasks, 5_000)) == for(i <- 1..5, do: {:ok, i})
    end
  end

  describe "bucket exhaustion via headers" do
    test "bucket with remaining=0 delays next request" do
      bucket = "/channels/11111111111111111/messages"

      # Measured from before the bucket is reported spent: however long the test takes to get
      # to its second request, that request cannot be let through before the window is over.
      start = System.monotonic_time(:millisecond)

      # First request succeeds and reports exhausted bucket
      RateLimiter.queue(:get, bucket, fn ->
        RateLimiter.report_headers(
          EDA.HTTP.Bucket.key(:get, bucket),
          [
            {"x-ratelimit-remaining", "0"},
            {"x-ratelimit-reset-after", "0.3"},
            {"x-ratelimit-bucket", "test-bucket-exhaust"}
          ]
        )

        {:ok, "first"}
      end)

      # A cast: read the state back so that it is applied before the second request.
      :sys.get_state(RateLimiter)

      result = RateLimiter.queue(:get, bucket, fn -> {:ok, "second"} end)

      elapsed = System.monotonic_time(:millisecond) - start
      assert result == {:ok, "second"}
      assert elapsed >= 300
    end
  end

  describe "Discord bucket hash mapping" do
    test "maps route key to discord bucket hash" do
      bucket = "/channels/22222222222222222/messages"
      bucket_key = EDA.HTTP.Bucket.key(:post, bucket)

      RateLimiter.queue(:post, bucket, fn ->
        RateLimiter.report_headers(bucket_key, [
          {"x-ratelimit-remaining", "4"},
          {"x-ratelimit-reset-after", "5.0"},
          {"x-ratelimit-bucket", "discord-hash-abc123"}
        ])

        {:ok, "mapped"}
      end)

      Process.sleep(10)

      # Verify the mapping worked by checking that another request to same route succeeds
      result = RateLimiter.queue(:post, bucket, fn -> {:ok, "next"} end)
      assert result == {:ok, "next"}
    end
  end

  describe "priority queue" do
    test "urgent requests are served before normal and low" do
      # Exhaust a shared bucket
      shared_bucket = "/guilds/33333333333333333/test"
      shared_key = EDA.HTTP.Bucket.key(:get, shared_bucket)

      # Far longer than it takes to queue the three requests, however loaded the suite is — the
      # bucket is freed explicitly below. With 0.2 s, the last one (urgent) sometimes arrived after
      # the reset, found the low one already served, and the test failed one full run in ten.
      RateLimiter.report_headers(shared_key, [
        {"x-ratelimit-remaining", "0"},
        {"x-ratelimit-reset-after", "5.0"},
        {"x-ratelimit-bucket", "priority-test-bucket"}
      ])

      Process.sleep(10)

      order = :counters.new(1, [:write_concurrency])
      results = Agent.start_link(fn -> [] end) |> elem(1)

      # Queue low, normal, and urgent in that order
      t_low =
        Task.async(fn ->
          RateLimiter.queue(
            :get,
            shared_bucket,
            fn ->
              pos = :counters.add(order, 1, 1) || :counters.get(order, 1)
              Agent.update(results, fn list -> list ++ [{:low, pos}] end)
              {:ok, :low}
            end,
            priority: :low
          )
        end)

      t_normal =
        Task.async(fn ->
          RateLimiter.queue(
            :get,
            shared_bucket,
            fn ->
              pos = :counters.add(order, 1, 1) || :counters.get(order, 1)
              Agent.update(results, fn list -> list ++ [{:normal, pos}] end)
              {:ok, :normal}
            end,
            priority: :normal
          )
        end)

      t_urgent =
        Task.async(fn ->
          RateLimiter.queue(
            :get,
            shared_bucket,
            fn ->
              pos = :counters.add(order, 1, 1) || :counters.get(order, 1)
              Agent.update(results, fn list -> list ++ [{:urgent, pos}] end)
              {:ok, :urgent}
            end,
            priority: :urgent
          )
        end)

      # Wait until all three are in the queue: that queue, sorted by priority, is what decides the
      # order they are granted in.
      wait_until(fn -> queued_for(shared_key) == 3 end)
      assert queued_priorities(shared_key) == [0, 1, 2]

      # Free the bucket and let it drain.

      RateLimiter.report_headers(shared_key, [
        {"x-ratelimit-remaining", "0"},
        {"x-ratelimit-reset-after", "0.01"},
        {"x-ratelimit-bucket", "priority-test-bucket"}
      ])

      Process.sleep(20)
      send(RateLimiter, :process_queue)

      assert [{:ok, :low}, {:ok, :normal}, {:ok, :urgent}] =
               Task.await_many([t_low, t_normal, t_urgent], 5000)

      # Once granted, the three run at the same time, each in its own process, so the order they
      # finish in says nothing about priority; the queue order above does.
      finished = results |> Agent.get(& &1) |> Enum.map(fn {priority, _} -> priority end)
      Agent.stop(results)
      assert Enum.sort(finished) == [:low, :normal, :urgent]
    end
  end

  # A queued request is held under the bucket key of its route, EDA.HTTP.Bucket.key/2.
  defp queued_for(bucket_key) do
    RateLimiter
    |> :sys.get_state()
    |> Map.fetch!(:queue)
    |> Enum.count(fn {_priority, _at, _from, bucket} -> bucket == bucket_key end)
  end

  # 0 is urgent, 1 normal, 2 low, in the order the queue holds them.
  defp queued_priorities(bucket_key) do
    RateLimiter
    |> :sys.get_state()
    |> Map.fetch!(:queue)
    |> Enum.filter(fn {_priority, _at, _from, bucket} -> bucket == bucket_key end)
    |> Enum.map(fn {priority, _at, _from, _bucket} -> priority end)
  end

  # Reports a response's rate limit headers for a path, as the HTTP client does.
  defp report(method, path, remaining, reset_after, hash) do
    RateLimiter.report_headers(EDA.HTTP.Bucket.key(method, path), [
      {"x-ratelimit-remaining", to_string(remaining)},
      {"x-ratelimit-reset-after", to_string(reset_after)},
      {"x-ratelimit-bucket", hash}
    ])

    # A cast: read the state back so that it is applied before the test goes on.
    :sys.get_state(RateLimiter)
    :ok
  end

  # Whether a request is let through within `limit` ms. The limits these tests set are of
  # seconds, so that a machine stalling for a while changes no answer: a test here may not
  # depend on a short window outliving its own setup.
  defp grant(method, path, limit, opts \\ []) do
    task = Task.async(fn -> RateLimiter.queue(method, path, fn -> {:ok, :granted} end, opts) end)

    case Task.yield(task, limit) do
      {:ok, {:ok, :granted}} -> {:granted, task}
      nil -> {:waiting, task}
    end
  end

  defp wake, do: :sys.get_state(RateLimiter).wake

  # Frees a bucket a test exhausted, and lets what it queued through, so nothing outlives it.
  defp release(method, path, hash, tasks) do
    report(method, path, 5, 0.0, hash)
    send(RateLimiter, :process_queue)
    Task.await_many(tasks, 5_000)
  end

  describe "a route's hash and its major parameter" do
    # What Discord does: every channel answers the same route with the same hash.
    test "a channel that spent its limit does not hold back another channel" do
      spent = "/channels/61111111111111111/messages"
      other = "/channels/62222222222222222/messages"

      report(:post, other, 5, 5.0, "hash-post-message")
      report(:post, spent, 0, 10.0, "hash-post-message")

      assert {:granted, _task} = grant(:post, other, 2_000)

      # The channel that spent it does wait.
      assert {:waiting, task} = grant(:post, spent, 100)
      assert queued_for(EDA.HTTP.Bucket.key(:post, spent)) == 1

      release(:post, spent, "hash-post-message", [task])
    end

    test "nor another guild, nor another webhook" do
      for {spent, other} <- [
            {"/guilds/63333333333333333/bans", "/guilds/64444444444444444/bans"},
            {"/webhooks/65555555555555555/tokenA", "/webhooks/65555555555555555/tokenB"}
          ] do
        hash = "hash-" <> spent
        report(:get, other, 5, 5.0, hash)
        report(:get, spent, 0, 10.0, hash)

        assert {:granted, _task} = grant(:get, other, 2_000)

        assert {:waiting, task} = grant(:get, spent, 100)
        release(:get, spent, hash, [task])
      end
    end

    test "a channel never called before is not held back by one that spent the route's limit" do
      spent = "/channels/66666666666666666/typing"
      fresh = "/channels/67777777777777777/typing"

      report(:post, spent, 0, 10.0, "hash-typing")

      assert {:granted, _task} = grant(:post, fresh, 2_000)

      assert {:waiting, task} = grant(:post, spent, 100)
      release(:post, spent, "hash-typing", [task])
    end

    test "two routes Discord counts together share the count, on the same channel only" do
      channel = "68888888888888888"
      elsewhere = "69999999999999999"

      # Both routes answer with the same hash.
      report(:get, "/channels/#{elsewhere}/pins", 5, 5.0, "hash-shared")
      report(:put, "/channels/#{channel}/pins/70000000000000001", 0, 10.0, "hash-shared")

      assert {:waiting, task} = grant(:get, "/channels/#{channel}/pins", 100)

      assert {:granted, _task} = grant(:get, "/channels/#{elsewhere}/pins", 2_000)

      release(:put, "/channels/#{channel}/pins/70000000000000001", "hash-shared", [task])
    end

    test "a 429 holds back the channel it came from alone" do
      spent = "/channels/71111111111111111/messages"
      other = "/channels/72222222222222222/messages"

      report(:post, spent, 3, 5.0, "hash-429")
      report(:post, other, 3, 5.0, "hash-429")
      RateLimiter.report_rate_limited(EDA.HTTP.Bucket.key(:post, spent), 10_000, false)
      :sys.get_state(RateLimiter)

      assert {:granted, _task} = grant(:post, other, 2_000)

      assert {:waiting, task} = grant(:post, spent, 100)
      release(:post, spent, "hash-429", [task])
    end

    test "a request queued before its route's hash was known is freed by that hash's count" do
      path = "/channels/73333333333333333/messages"
      key = EDA.HTTP.Bucket.key(:delete, path <> "/74444444444444444")

      # A 429 before any header named the hash: the count is kept under the route.
      RateLimiter.report_rate_limited(key, 10_000, false)
      :sys.get_state(RateLimiter)

      assert {:waiting, task} = grant(:delete, path <> "/74444444444444444", 100)

      # The hash arrives, with room: the queued request goes.
      report(:delete, path <> "/74444444444444444", 2, 5.0, "hash-late")
      send(RateLimiter, :process_queue)
      assert {:ok, :granted} = Task.await(task, 1_000)
    end
  end

  describe "the queue" do
    test "a request waiting on its own limit does not hold back the one behind it" do
      long = "/channels/75555555555555555/messages"
      short = "/channels/76666666666666666/messages"

      report(:post, long, 0, 10.0, "hash-queue")
      report(:post, short, 0, 10.0, "hash-queue")

      # Urgent, so it is ahead in the queue of the one queued after it.
      assert {:waiting, held} = grant(:post, long, 50, priority: :urgent)
      assert {:waiting, behind} = grant(:post, short, 50, priority: :low)

      # The limit of the second is over, that of the first is not.
      report(:post, short, 5, 0.0, "hash-queue")
      send(RateLimiter, :process_queue)

      assert {:ok, :granted} = Task.await(behind, 2_000)
      assert queued_for(EDA.HTTP.Bucket.key(:post, long)) == 1

      release(:post, long, "hash-queue", [held])
    end

    test "is woken for the request that can go soonest, wherever it is in the queue" do
      long = "/channels/75555555555555557/messages"
      short = "/channels/76666666666666667/messages"

      report(:post, long, 0, 10.0, "hash-soonest")
      report(:post, short, 0, 0.3, "hash-soonest")

      assert {:waiting, held} = grant(:post, long, 50, priority: :urgent)

      # Nothing frees it but its own window: woken for the first request only, it would wait
      # that one's ten seconds.
      assert {:granted, _task} = grant(:post, short, 5_000, priority: :low)
      assert queued_for(EDA.HTTP.Bucket.key(:post, long)) == 1

      release(:post, long, "hash-soonest", [held])
    end

    test "has one timer, however many requests wait" do
      held = "/channels/80000000000000001/messages"
      brief = "/channels/80000000000000002/messages"

      report(:post, held, 0, 10.0, "hash-timer")
      report(:post, brief, 0, 5.0, "hash-timer")

      assert {:waiting, held_task} = grant(:post, held, 20)
      assert {first, first_at} = wake()
      assert is_integer(Process.read_timer(first))

      # A request that can go sooner: the timer is set again, for it, and the other is gone.
      assert {:waiting, brief_task} = grant(:post, brief, 20)
      assert {second, second_at} = wake()
      assert second_at < first_at
      assert Process.read_timer(first) == false
      assert Process.read_timer(second) <= 5_000

      # Nine more that can go no sooner: nothing is armed for them.
      more = for _ <- 1..9, do: elem(grant(:post, brief, 0), 1)
      wait_until(fn -> queued_for(EDA.HTTP.Bucket.key(:post, brief)) == 10 end)
      assert wake() == {second, second_at}

      # The ten go; the timer is now the one of the request still held.
      release(:post, brief, "hash-timer", [brief_task | more])
      assert {third, _at} = wake()
      assert Process.read_timer(second) == false
      assert is_integer(Process.read_timer(third))

      release(:post, held, "hash-timer", [held_task])
      assert wake() == nil
      assert Process.read_timer(third) == false
    end

    test "priority still decides between requests that can both go" do
      path = "/channels/77777777777777777/messages"
      report(:post, path, 0, 10.0, "hash-order")

      parent = self()

      tasks =
        for priority <- [:low, :normal, :urgent] do
          task =
            Task.async(fn ->
              RateLimiter.queue(:post, path, fn -> send(parent, {:ran, priority}) end,
                priority: priority
              )
            end)

          wait_until(fn ->
            length(queued_priorities(EDA.HTTP.Bucket.key(:post, path))) >=
              Enum.find_index([:low, :normal, :urgent], &(&1 == priority)) + 1
          end)

          task
        end

      assert queued_priorities(EDA.HTTP.Bucket.key(:post, path)) == [0, 1, 2]
      release(:post, path, "hash-order", tasks)

      for priority <- [:low, :normal, :urgent], do: assert_received({:ran, ^priority})
    end
  end

  describe "counts whose window is over" do
    test "are dropped, the others kept" do
      report(:get, "/guilds/78888888888888888/roles", 3, 0.0, "hash-sweep")
      report(:get, "/guilds/79999999999999999/roles", 3, 60.0, "hash-sweep")

      over = {"hash-sweep", "78888888888888888"}
      live = {"hash-sweep", "79999999999999999"}

      assert %{^over => _, ^live => _} = :sys.get_state(RateLimiter).buckets

      swept = RateLimiter.sweep(:sys.get_state(RateLimiter), System.monotonic_time(:millisecond))

      refute Map.has_key?(swept.buckets, over)
      assert Map.has_key?(swept.buckets, live)
      # What was learnt about the route is kept: it does not expire.
      assert swept.route_to_discord["/guilds/:major/roles"] == "hash-sweep"
    end

    test "are swept by a timer the limiter keeps armed" do
      over = {"hash-armed", "81111111111111111"}
      report(:get, "/guilds/81111111111111111/roles", 3, 0.0, "hash-armed")

      before = :sys.get_state(RateLimiter)
      assert Map.has_key?(before.buckets, over)
      assert is_integer(Process.read_timer(before.sweep_timer))

      send(RateLimiter, :sweep_buckets)
      swept = :sys.get_state(RateLimiter)

      refute Map.has_key?(swept.buckets, over)
      assert swept.sweep_timer != before.sweep_timer
      assert is_integer(Process.read_timer(swept.sweep_timer))
      assert Process.read_timer(before.sweep_timer) == false
    end
  end

  defp wait_until(check, attempts \\ 200) do
    cond do
      check.() -> :ok
      attempts == 0 -> flunk("condition never met")
      true -> Process.sleep(5) && wait_until(check, attempts - 1)
    end
  end

  describe "per-major-parameter isolation" do
    test "different guilds use different buckets" do
      bucket1 = "/guilds/44444444444444444/bans"
      bucket2 = "/guilds/55555555555555555/bans"

      key1 = EDA.HTTP.Bucket.key(:get, bucket1)
      key2 = EDA.HTTP.Bucket.key(:get, bucket2)

      assert key1 != key2

      # Exhaust bucket1
      RateLimiter.report_headers(key1, [
        {"x-ratelimit-remaining", "0"},
        {"x-ratelimit-reset-after", "10.0"}
      ])

      Process.sleep(10)

      # bucket2 is not held for those ten seconds
      assert {:granted, _task} = grant(:get, bucket2, 2_000)
    end
  end

  describe "max retries" do
    test "gives up after max retries" do
      result =
        RateLimiter.queue(:get, "/test/max-retry", fn ->
          {:error, {:rate_limited, 10}}
        end)

      assert result == {:error, :max_retries_exceeded}
    end
  end

  describe "global rate limit" do
    test "global 429 blocks all buckets temporarily" do
      bucket_key = EDA.HTTP.Bucket.key(:get, "/test/global-block")

      # Measured from before the block is reported, so that a slow test changes nothing.
      start = System.monotonic_time(:millisecond)
      RateLimiter.report_rate_limited(bucket_key, 300, true)
      :sys.get_state(RateLimiter)

      result =
        RateLimiter.queue(:get, "/channels/66666666666666666/messages", fn ->
          {:ok, "after-global"}
        end)

      elapsed = System.monotonic_time(:millisecond) - start
      assert result == {:ok, "after-global"}
      # Should have waited for the global block
      assert elapsed >= 300
    end
  end

  describe "telemetry" do
    test "emits acquire telemetry" do
      test_pid = self()

      :telemetry.attach(
        "test-rl-acquire",
        [:eda, :rest, :rate_limiter, :acquire],
        fn _event, measurements, _metadata, _config ->
          send(test_pid, {:acquire_telemetry, measurements})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach("test-rl-acquire") end)

      RateLimiter.queue(:get, "/test/telemetry-acquire", fn -> {:ok, "ok"} end)

      # Generous on purpose: what is under test is that the event fires with
      # queue_depth, not how quickly it arrives.
      assert_receive {:acquire_telemetry, %{queue_depth: _}}, 5_000
    end

    test "emits rate_limited telemetry on 429 retry" do
      test_pid = self()
      call_count = :counters.new(1, [])

      :telemetry.attach(
        "test-rl-limited",
        [:eda, :rest, :rate_limiter, :rate_limited],
        fn _event, measurements, _metadata, _config ->
          send(test_pid, {:rl_telemetry, measurements})
        end,
        nil
      )

      on_exit(fn -> :telemetry.detach("test-rl-limited") end)

      RateLimiter.queue(:get, "/test/telemetry-429", fn ->
        :counters.add(call_count, 1, 1)

        if :counters.get(call_count, 1) == 1 do
          {:error, {:rate_limited, 10}}
        else
          {:ok, "recovered"}
        end
      end)

      assert_receive {:rl_telemetry, %{retry_after_ms: 10}}, 5_000
    end
  end
end
