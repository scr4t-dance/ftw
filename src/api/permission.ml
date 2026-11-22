
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

include Lib.Permission

type Lib.Error.descr +=
  | Forbidden of {
      user : User.t option;
      perm : t;
    }

let check ~st ?user perm =
  Db.Permission.check ~st:(State.db st) ?user perm

let ensure ~st ?user perm =
  if check ~st ?user perm then Ok ()
  else Error (Lib.Error.mk (Forbidden { user; perm; }))

let all_allowed l =
  let rec aux acc = function
    | [] -> ok (List.rev acc)
    | Ok x :: r -> aux (x :: acc) r
    | (Error err as res) :: r ->
      begin match err.Lib.Error.descr with
        | Forbidden _ -> aux acc r
        | _ -> res
      end
  in
  aux [] l

