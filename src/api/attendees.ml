
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Dancer getters *)
(* ************************************************************************* *)

let get ~st ?user:_ ev =
  (* TODO: add a permission (and associated check) for this *)
  let dancer = Db.Attendees.get ~st:(State.db st) ~ev in
  ok dancer

let fuzzy_search ~st ?user:_ ev pattern =
  (* TODO: add a permission (and associated check) for this *)
  let res = Db.Attendees.Fuzzy.search ~st:(State.db st) ~ev ~pattern in
  ok res

