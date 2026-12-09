#!/usr/bin/env escript
-mode(compile).

main(["server", Port]) ->
    {ok, Listener} = gen_tcp:listen(list_to_integer(Port), socket_options() ++ [{reuseaddr, true}]),
    Exchange = spawn(fun() -> exchange(1, #{}, #{}) end),
    accept_clients(Listener, Exchange);
main(["client", Host, Port]) ->
    io:setopts(standard_io, [{encoding, unicode}]),
    {ok, Socket} = gen_tcp:connect(Host, list_to_integer(Port), socket_options()),
    try console(Socket) after gen_tcp:close(Socket) end;
main(_) ->
    io:format(standard_error,
              "Usage: escript book_exchange.escript server PORT | client HOST PORT~n", []),
    halt(1).

socket_options() ->
    [binary, {active, false}, {packet, line}].

accept_clients(Listener, Exchange) ->
    {ok, Socket} = gen_tcp:accept(Listener),
    Client = spawn(fun() ->
        receive ready -> try serve(Socket, Exchange) after gen_tcp:close(Socket) end end
    end),
    ok = gen_tcp:controlling_process(Socket, Client),
    Client ! ready,
    accept_clients(Listener, Exchange).

serve(Socket, Exchange) ->
    case gen_tcp:recv(Socket, 0) of
        {ok, Line} ->
            Exchange ! {self(), parse(Line)},
            receive
                {response, Response} ->
                    case gen_tcp:send(Socket, [Response, "\n"]) of
                        ok -> serve(Socket, Exchange);
                        {error, _} -> ok
                    end
            end;
        {error, _} -> ok
    end.

parse(Line) ->
    case unicode:characters_to_list(Line) of
        Text when is_list(Text) ->
            case string:lexemes(Text, " \t\r\n") of
                ["OFFER", User, Give, Want] when Give =/= Want -> {offer, User, Give, Want};
                ["STATUS", Number] ->
                    try {status, list_to_integer(Number)} catch error:badarg -> invalid end;
                _ -> invalid
            end;
        _ -> invalid
    end.

exchange(Next, Pending, Status) ->
    receive
        {Client, {offer, User, Give, Want}} ->
            Opposite = {Want, Give},
            OppositeOffers = maps:get(Opposite, Pending, queue:new()),
            case take_match(User, OppositeOffers, queue:new()) of
                none ->
                    Key = {Give, Want},
                    Offers = queue:in({User, Next}, maps:get(Key, Pending, queue:new())),
                    Client ! {response, ["OPEN ", integer_to_list(Next)]},
                    exchange(Next + 1, Pending#{Key => Offers}, Status#{Next => open});
                {Other, Remaining} ->
                    NewPending = case queue:is_empty(Remaining) of
                        true -> maps:remove(Opposite, Pending);
                        false -> Pending#{Opposite => Remaining}
                    end,
                    Client ! {response, match_response(Next, Other)},
                    exchange(Next + 1, NewPending, Status#{Next => Other, Other => Next})
            end;
        {Client, {status, Id}} ->
            Response = case maps:get(Id, Status, unknown) of
                unknown -> "ERR";
                open -> ["OPEN ", integer_to_list(Id)];
                Other -> match_response(Id, Other)
            end,
            Client ! {response, Response},
            exchange(Next, Pending, Status);
        {Client, invalid} ->
            Client ! {response, "ERR"},
            exchange(Next, Pending, Status)
    end.

take_match(User, Offers, Skipped) ->
    case queue:out(Offers) of
        {empty, _} -> none;
        {{value, {User, _} = Offer}, Rest} -> take_match(User, Rest, queue:in(Offer, Skipped));
        {{value, {_, Id}}, Rest} -> {Id, queue:join(Skipped, Rest)}
    end.

match_response(Id, Other) ->
    ["MATCH ", integer_to_list(Id), " ", integer_to_list(Other)].

console(Socket) ->
    case io:get_line("") of
        eof -> ok;
        {error, Reason} -> error(Reason);
        Line ->
            Command = string:chomp(Line),
            ok = gen_tcp:send(Socket, unicode:characters_to_binary([Command, "\n"])),
            {ok, Response} = gen_tcp:recv(Socket, 0),
            io:put_chars(unicode:characters_to_list(Response)),
            console(Socket)
    end.
