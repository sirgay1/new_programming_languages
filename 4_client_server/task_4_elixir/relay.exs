defmodule Relay do
  def server(port, stages) when stages in 1..20 do
    {:ok, socket} = :gen_udp.open(port, [:binary, :inet6, {:ipv6_v6only, false}, {:active, false}])
    receive_results(socket, stages, %{})
  end

  defp receive_results(socket, stages, teams) do
    {:ok, {address, port, packet}} = :gen_udp.recv(socket, 0)
    {response, teams} = handle(words(packet), stages, teams)
    if response, do: :gen_udp.send(socket, address, port, response)
    receive_results(socket, stages, teams)
  end

  defp handle(["LEG", id, team, stage_text, time_text], stages, teams) do
    with {stage, ""} when stage in 1..stages <- Integer.parse(stage_text),
         {millis, ""} when millis > 0 <- Integer.parse(time_text) do
      legs = Map.get(teams, team, %{})

      case Map.fetch(legs, stage) do
        :error -> {"OK #{id}", Map.put(teams, team, Map.put(legs, stage, millis))}
        {:ok, ^millis} -> {"OK #{id}", teams}
        {:ok, _} -> {"ERR #{id}", teams}
      end
    else
      _ -> {"ERR #{id}", teams}
    end
  end

  defp handle(["RESULT", id, team], stages, teams) do
    legs = Map.get(teams, team, %{})
    received = map_size(legs)

    if received == stages do
      {"TOTAL #{id} #{Enum.sum(Map.values(legs))}", teams}
    else
      {"PROGRESS #{id} #{received} #{stages}", teams}
    end
  end

  defp handle([_, id | _], _stages, teams), do: {"ERR #{id}", teams}
  defp handle(_, _stages, teams), do: {nil, teams}

  def client(host, port, timeout) when timeout > 0 do
    {family, address} =
      case :inet.getaddr(String.to_charlist(host), :inet) do
        {:ok, address} -> {:inet, address}
        {:error, _} ->
          {:ok, address} = :inet.getaddr(String.to_charlist(host), :inet6)
          {:inet6, address}
      end

    {:ok, socket} = :gen_udp.open(0, [:binary, family, {:active, false}])

    try do
      for line <- IO.stream(:stdio, :line) do
        packet = String.trim(line)

        case words(packet) do
          [_, id | _] ->
            IO.puts(request(socket, address, port, packet, id, timeout, 3))

          _ ->
            IO.puts("ERR expected a command and request id")
        end
      end
    after
      :gen_udp.close(socket)
    end
  end

  defp request(_socket, _address, _port, _packet, id, _timeout, 0), do: "TIMEOUT #{id}"

  defp request(socket, address, port, packet, id, timeout, remaining) do
    :ok = :gen_udp.send(socket, address, port, packet)
    deadline = System.monotonic_time(:millisecond) + timeout

    case await_response(socket, address, port, id, deadline) do
      :timeout -> request(socket, address, port, packet, id, timeout, remaining - 1)
      {:ok, response} -> response
    end
  end

  defp await_response(socket, address, port, id, deadline) do
    remaining = deadline - System.monotonic_time(:millisecond)

    if remaining <= 0 do
      :timeout
    else
      case :gen_udp.recv(socket, 0, remaining) do
        {:ok, {^address, ^port, packet}} ->
          if response_for?(words(packet), id) do
            {:ok, packet}
          else
            await_response(socket, address, port, id, deadline)
          end

        {:ok, _} ->
          await_response(socket, address, port, id, deadline)

        {:error, :timeout} ->
          :timeout
      end
    end
  end

  defp response_for?([type, id], id) when type in ["OK", "ERR"], do: true
  defp response_for?(["TOTAL", id, _], id), do: true
  defp response_for?(["PROGRESS", id, _, _], id), do: true
  defp response_for?(_, _), do: false

  defp words(packet) do
    if String.valid?(packet), do: String.split(packet), else: []
  end
end

case System.argv() do
  ["server", port, stages] ->
    Relay.server(String.to_integer(port), String.to_integer(stages))

  ["client", host, port, timeout] ->
    Relay.client(host, String.to_integer(port), String.to_integer(timeout))

  _ ->
    IO.puts(:stderr, "Usage: elixir relay.exs server PORT STAGES | client HOST PORT TIMEOUT_MS")
    System.halt(1)
end
