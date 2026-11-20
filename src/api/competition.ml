
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Event getters *)
(* ************************************************************************* *)

let get ~st ?user ?ev id =
  let* comp = Db.Competition.get ~st:(State.db st) id in
  let* ev =
    match ev with
    | Some ev -> ok ev
    | None -> Event.get ~st ?user (Lib.Competition.event comp)
  in
  let* () = Permission.ensure ~st ?user (View_comp { ev; comp; }) in
  ok @@ comp

