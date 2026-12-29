defmodule EDA.HTTP.TimeoutTest do
  # Not async: the base URL, the timeout and the HTTP client's pooling are application env.
  use ExUnit.Case

  alias EDA.HTTP.Client

  # A server that accepts a connection, reads what it is sent, and never answers.
  defp silent_server do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false])
    {:ok, port} = :inet.port(listener)
    test = self()

    acceptor =
      spawn_link(fn ->
        accept_and_hold(listener, test, [])
      end)

    on_exit(fn ->
      Process.exit(acceptor, :kill)
      :gen_tcp.close(listener)
    end)

    port
  end

  defp accept_and_hold(listener, test, held) do
    case :gen_tcp.accept(listener) do
      {:ok, socket} ->
        send(test, :connection_accepted)
        accept_and_hold(listener, test, [socket | held])

      {:error, _closed} ->
        :ok
    end
  end

  # The call runs in a task with a hard limit, so a request without a timeout fails the test
  # instead of hanging the suite.
  defp bounded(fun) do
    task = Task.async(fun)
    started = System.monotonic_time(:millisecond)

    case Task.yield(task, 5_000) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> {result, System.monotonic_time(:millisecond) - started}
      nil -> :still_waiting
    end
  end

  setup do
    port = silent_server()
    Application.put_env(:eda, :base_url, "http://127.0.0.1:#{port}")
    Application.put_env(:eda, :token, "test-token")
    Application.put_env(:eda, :rest_timeout, 300)

    on_exit(fn ->
      Application.delete_env(:eda, :base_url)
      Application.delete_env(:eda, :rest_timeout)
      # The suite runs without pooling; see test_helper.exs.
      Application.put_env(:hackney, :use_default_pool, false)
    end)

    :ok
  end

  # Pooled is what production does, and the case that waited without limit: the HTTP client's
  # own default of 5 seconds only applies outside the pool.
  for {name, pooled?} <- [{"on a pooled connection", true}, {"outside the pool", false}] do
    describe "a request Discord never answers, #{name}" do
      setup do
        Application.put_env(:hackney, :use_default_pool, unquote(pooled?))
        :ok
      end

      test "GET gives up after the timeout" do
        assert {{:error, %HTTPoison.Error{reason: :timeout}}, elapsed} =
                 bounded(fn -> Client.get("/guilds/1") end)

        assert_received :connection_accepted
        assert elapsed >= 300
      end

      test "POST gives up after the timeout" do
        assert {{:error, %HTTPoison.Error{reason: :timeout}}, _elapsed} =
                 bounded(fn -> Client.post("/channels/1/messages", %{content: "hi"}) end)

        assert_received :connection_accepted
      end

      test "an upload gives up after the timeout" do
        file = EDA.File.from_binary("hello", "a.txt")

        assert {{:error, %HTTPoison.Error{reason: :timeout}}, _elapsed} =
                 bounded(fn ->
                   Client.request_multipart(:post, "/channels/1/messages", %{}, [file])
                 end)

        assert_received :connection_accepted
      end

      test "an interaction response gives up after the timeout" do
        assert {{:error, %HTTPoison.Error{reason: :timeout}}, _elapsed} =
                 bounded(fn -> Client.interaction_request("/interactions/1/t/callback", %{}) end)

        assert_received :connection_accepted
      end

      test "an interaction response with a file gives up after the timeout" do
        file = EDA.File.from_binary("hello", "a.txt")

        assert {{:error, %HTTPoison.Error{reason: :timeout}}, _elapsed} =
                 bounded(fn ->
                   Client.interaction_request_multipart("/interactions/1/t/callback", %{}, [file])
                 end)

        assert_received :connection_accepted
      end
    end
  end

  # A server that answers slowly: the headers, then the body a piece every 100 ms for 900 ms,
  # three times the timeout in all.
  defp slow_server do
    {:ok, listener} = :gen_tcp.listen(0, [:binary, ip: {127, 0, 0, 1}, active: false])
    {:ok, port} = :inet.port(listener)

    server =
      spawn_link(fn ->
        {:ok, socket} = :gen_tcp.accept(listener)
        {:ok, _request} = :gen_tcp.recv(socket, 0)
        body = ~s({"id":"1","name":"slow"})

        :gen_tcp.send(
          socket,
          "HTTP/1.1 200 OK\r\ncontent-type: application/json\r\n" <>
            "content-length: #{byte_size(body)}\r\nconnection: close\r\n\r\n"
        )

        chunk = max(div(byte_size(body), 9), 1)

        for <<piece::binary-size(^chunk) <- body>> do
          Process.sleep(100)
          :gen_tcp.send(socket, piece)
        end

        rest = rem(byte_size(body), chunk)
        :gen_tcp.send(socket, binary_part(body, byte_size(body) - rest, rest))
        :gen_tcp.close(socket)
      end)

    on_exit(fn ->
      Process.exit(server, :kill)
      :gen_tcp.close(listener)
    end)

    port
  end

  for {name, pooled?} <- [{"on a pooled connection", true}, {"outside the pool", false}] do
    test "an answer that keeps arriving is not cut, #{name}" do
      Application.put_env(:hackney, :use_default_pool, unquote(pooled?))
      Application.put_env(:eda, :base_url, "http://127.0.0.1:#{slow_server()}")

      assert {{:ok, %{"id" => "1", "name" => "slow"}}, elapsed} =
               bounded(fn -> Client.get("/guilds/1") end)

      # Longer than the timeout, which bounds each wait and not the request.
      assert elapsed > 600
    end
  end

  describe "the timeout" do
    test "is 15 seconds unless configured" do
      Application.delete_env(:eda, :rest_timeout)
      assert Client.http_options() == [recv_timeout: 15_000]
    end

    test "is what `config :eda, rest_timeout:` says, :infinity included" do
      Application.put_env(:eda, :rest_timeout, 2_500)
      assert Client.http_options() == [recv_timeout: 2_500]

      Application.put_env(:eda, :rest_timeout, :infinity)
      assert Client.http_options() == [recv_timeout: :infinity]
    end
  end
end
