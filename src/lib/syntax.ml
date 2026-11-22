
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

