
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* convenient type alias *)
type 'a res = ('a, Error.t) result
type msg = Format.formatter -> unit

(* Result helpers *)
(* ************************************************************************* *)

module Result = struct
  include Result

  let product r0 r1 =
    match r0, r1 with
    | (Error _ as r), _
    | _, (Error _ as r) -> r
    | Ok v0, Ok v1 -> Ok (v0, v1)

  module List = struct

    let rec iter f = function
      | [] -> ok ()
      | x :: r -> bind (f x) (fun () -> iter f r)

    let all l =
      let rec aux acc = function
        | [] -> ok (List.rev acc)
        | Ok x :: r -> aux (x :: acc) r
        | (Error _ as res) :: _ -> res
      in
      aux [] l

  end

end

(* Error helpers *)
(* ************************************************************************* *)

let ok x =
  Ok x

let err descr =
  Error (Error.mk descr)

let msg = Format.dprintf

let with_ctx frame f =
  match f () with
  | Ok _ as res -> res
  | Error err -> Error (Error.push frame err)


(* Exception handling *)
(* ************************************************************************* *)

let exn_handlers = ref []

let register_exn_handler f = exn_handlers := f :: !exn_handlers

let exn_to_err exn =
  let rec loop = function
    | [] -> raise exn
    | f :: r ->
      begin match f exn with
        | Some error -> Error error
        | None -> loop r
      end
  in
  loop !exn_handlers

let wrap f () = try f () with exn -> exn_to_err exn

(* Jumps with an exception *)
(* ************************************************************************* *)

exception Jump of Error.t

let () =
  register_exn_handler @@ function
  | Jump error -> Some error
  | _ -> None

let unwrap = function
  | Ok x -> x
  | Error err -> raise (Jump err)


(* Monadic and infix/prefix operators *)
(* ************************************************************************* *)

(* for result *)
let ( let* ) = Result.bind
let ( and* ) = Result.product
let ( let+ ) = Result.map
let ( and+ ) = Result.product

(* for errors *)
let ( %> ) = Error.frame
let ( let@ ) = with_ctx

(* wrapping errors *)
let ( let$ ) () f = wrap f ()
let ( let@? ) frame f = with_ctx frame (wrap f)

