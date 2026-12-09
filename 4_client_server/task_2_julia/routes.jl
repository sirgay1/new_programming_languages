using Sockets
using Printf

struct Flight
    id::String
    destination::String
    departure::Int
    arrival::Int
end

function minutes(text)
    occursin(r"^[0-9]{2}:[0-9]{2}$", text) || return nothing
    hours = parse(Int, text[1:2])
    mins = parse(Int, text[4:5])
    return hours < 24 && mins < 60 ? 60 * hours + mins : nothing
end

function read_schedule(path)
    schedule = Dict{String, Vector{Flight}}()
    ids = Set{String}()
    for (number, line) in enumerate(eachline(path))
        fields = split(line)
        length(fields) == 5 || error("Invalid schedule line $number")
        id, origin, destination, departure, arrival = fields
        leaves = minutes(departure)
        arrives = minutes(arrival)
        if leaves === nothing || arrives === nothing || leaves >= arrives || id in ids
            error("Invalid schedule line $number")
        end
        push!(ids, id)
        push!(get!(Vector{Flight}, schedule, origin), Flight(id, destination, leaves, arrives))
    end
    return schedule
end

function route(schedule, origin, destination, earliest)
    best_time = 24 * 60
    best_ids = String[]
    first_legs = Dict{String, Flight}()
    for flight in get(schedule, origin, ())
        flight.departure >= earliest || continue
        if flight.destination == destination && flight.arrival < best_time
            best_time = flight.arrival
            best_ids = [flight.id]
        end
        # An earlier arrival at a transfer stop can catch every connection a later one can.
        prior = get(first_legs, flight.destination, nothing)
        if prior === nothing || flight.arrival < prior.arrival
            first_legs[flight.destination] = flight
        end
    end

    for (stop, first) in first_legs
        for second in get(schedule, stop, ())
            if second.destination == destination && second.departure >= first.arrival + 5 &&
               second.arrival < best_time
                best_time = second.arrival
                best_ids = [first.id, second.id]
            end
        end
    end
    isempty(best_ids) && return "NO ROUTE"
    return @sprintf("OK %02d:%02d %s", best_time ÷ 60, best_time % 60, join(best_ids, ' '))
end

function respond(schedule, line)
    isvalid(line) || return "ERR"
    fields = split(line)
    length(fields) == 4 && fields[1] == "ROUTE" || return "ERR"
    earliest = minutes(fields[4])
    earliest === nothing && return "ERR"
    return route(schedule, fields[2], fields[3], earliest)
end

function serve_client(socket, schedule)
    try
        for line in eachline(socket)
            println(socket, respond(schedule, line))
            flush(socket)
        end
    catch err
        err isa Base.IOError || rethrow()
    finally
        close(socket)
    end
end

function server(port, schedule)
    listener = listen(ip"0.0.0.0", port)
    try
        while true
            socket = accept(listener)
            @async serve_client(socket, schedule)
        end
    finally
        close(listener)
    end
end

function client(host, port)
    socket = connect(host, port)
    try
        for line in eachline(stdin)
            println(socket, line)
            flush(socket)
            eof(socket) && error("Server closed the connection")
            println(readline(socket))
        end
    finally
        close(socket)
    end
end

if length(ARGS) == 3 && ARGS[1] == "server"
    server(parse(Int, ARGS[2]), read_schedule(ARGS[3]))
elseif length(ARGS) == 3 && ARGS[1] == "client"
    client(ARGS[2], parse(Int, ARGS[3]))
else
    println(stderr, "Usage: julia routes.jl server PORT SCHEDULE | client HOST PORT")
    exit(1)
end
