
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Dancer getters *)
(* ************************************************************************* *)

let get ~st ?user:_ id =
  let dancer = Db.Dancer.get ~st:(State.db st) id in
  ok dancer

let fuzzy_search ~st ?user:_ pattern =
  let res = Db.Dancer.Fuzzy.search ~st:(State.db st) ~pattern in
  ok res

(* Dancer setters *)
(* ************************************************************************* *)

let add ~st ?user ~first_name ~last_name ~as_leader ~as_follower () =
  (* TODO: add permission for that *)
  let* () = Permission.ensure ~st ?user Create_event in
  let dancer = Db.Dancer.add ~st:(State.db st) ~first_name ~last_name ~as_leader ~as_follower () in
  ok dancer

