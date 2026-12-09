open System
open System.Collections.Generic
open System.Globalization
open System.IO
open System.Text.RegularExpressions

let tokenPattern =
    Regex("""\G\s*(?<token>--|->|[{};\[\]=]|"[A-Za-z0-9_ -]*"|[A-Za-z_][A-Za-z0-9_]*|[0-9]+)""")

let identifierPattern = Regex("""^(?:[A-Za-z_][A-Za-z0-9_]*|[0-9]+|"[A-Za-z0-9_ -]*")$""")

let convert (text: string) =
    let failAt (index: int) message =
        let line = Regex.Split(text.Substring(0, index), "\r\n|\r|\n")
        failwithf "Line %d, column %d: %s" line.Length (line[line.Length - 1].Length + 1) message

    let mutable position = 0
    let nextToken () =
        while position < text.Length && Char.IsWhiteSpace(text[position]) do
            position <- position + 1
        if position = text.Length then
            "", position
        else
            let token = tokenPattern.Match(text, position)
            if not token.Success then failAt position "invalid token"
            let start = position
            position <- position + token.Length
            token.Groups["token"].Value, start

    let mutable current = nextToken ()
    let value () = fst current
    let advance () = current <- nextToken ()
    let expect token =
        if value () <> token then
            failAt (snd current) (sprintf "expected '%s'" token)
        advance ()

    let identifier () =
        let token = value ()
        if not (identifierPattern.IsMatch token) then
            failAt (snd current) "expected a vertex or graph identifier"
        advance ()
        if token[0] = '"' then token.Substring(1, token.Length - 2) else token

    let directed =
        match value () with
        | "digraph" -> true
        | "graph" -> false
        | _ -> failAt (snd current) "expected 'graph' or 'digraph'"
    advance ()
    if value () <> "{" then identifier () |> ignore
    expect "{"

    let nodes = ResizeArray<string>()
    let ids = Dictionary<string, int>(StringComparer.Ordinal)
    let edges = ResizeArray<int * int * int>()
    let edgeKeys = HashSet<int * int>()
    let nodeId label =
        match ids.TryGetValue label with
        | true, id -> id
        | false, _ ->
            let id = nodes.Count
            ids.Add(label, id)
            nodes.Add(label)
            id

    while value () <> "}" do
        let source = nodeId (identifier ())
        if value () = "->" || value () = "--" then
            let edgeStart = snd current
            expect (if directed then "->" else "--")
            let target = nodeId (identifier ())
            let key = if directed || source <= target then source, target else target, source
            if not (edgeKeys.Add key) then failAt edgeStart "duplicate edge"
            let weight =
                if value () = "[" then
                    expect "["
                    expect "weight"
                    expect "="
                    match Int32.TryParse(value (), NumberStyles.None, CultureInfo.InvariantCulture) with
                    | true, weight ->
                        advance ()
                        expect "]"
                        weight
                    | false, _ -> failAt (snd current) "expected an integer weight from 0 to 2147483647"
                else 1
            edges.Add(source, target, weight)
        expect ";"

    expect "}"
    if value () <> "" then failAt (snd current) "unexpected data after the graph"

    seq {
        yield "graph ["
        yield sprintf "  directed %d" (if directed then 1 else 0)
        for id in 0 .. nodes.Count - 1 do
            yield sprintf "  node [ id %d label \"%s\" ]" id nodes[id]
        for source, target, weight in edges do
            yield sprintf "  edge [ source %d target %d weight %d ]" source target weight
        yield "]"
    }

match fsi.CommandLineArgs |> Array.skip 1 with
| [| input; output |] ->
    try
        let graph = File.ReadAllText(input) |> convert
        File.WriteAllLines(output, graph)
    with error ->
        eprintfn "%s" error.Message
        exit 1
| _ ->
    eprintfn "Usage: dotnet fsi dot_to_gml.fsx INPUT.dot OUTPUT.gml"
    exit 1
