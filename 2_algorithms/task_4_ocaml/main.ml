type interval = { left : int; right : int; id : int }

let minimum_cover left right intervals =
  Array.sort (fun a b -> compare a.left b.left) intervals;
  let count = Array.length intervals in
  let next = ref 0 in
  let rec cover boundary selected =
    if boundary >= right then Some (List.rev selected)
    else
      let best = ref { left = boundary; right = boundary; id = max_int } in
      while !next < count && intervals.(!next).left <= boundary do
        let candidate = intervals.(!next) in
        if candidate.right > !best.right
           || (candidate.right = !best.right && candidate.id < !best.id)
        then best := candidate;
        incr next
      done;
      if !best.right <= boundary then None
      else cover !best.right (!best.id :: selected)
  in
  cover left []

let () =
  let read_int () = Scanf.scanf " %d" Fun.id in
  let left = read_int () in
  let right = read_int () in
  let count = read_int () in
  let intervals = Array.init count (fun index ->
    let left = read_int () in
    let right = read_int () in
    { left; right; id = index + 1 })
  in
  match minimum_cover left right intervals with
  | None -> print_endline "IMPOSSIBLE"
  | Some selected ->
      print_int (List.length selected);
      print_newline ();
      selected |> List.map string_of_int |> String.concat " " |> print_endline
