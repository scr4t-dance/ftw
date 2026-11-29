
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

open! Lib.Heat

(* Helpers *)
(* ************************************************************************* *)

let find_comp ~st ?comp phase =
  match comp with
  | Some comp -> ok comp
  | None -> Db.Competition.get ~st:(State.db st) (Lib.Phase.competition phase)

let find_ev ~st ?ev comp =
  match ev with
  | Some ev -> ok ev
  | None -> Db.Event.get ~st:(State.db st) (Lib.Competition.event comp)

(* Heat getters *)
(* ************************************************************************* *)


(* Heat setters *)
(* ************************************************************************* *)

let init ~st ?user ?ev ?comp ~phase targets =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_phase { ev; comp; phase; }) in
  let _ = Db.Heat.init ~st:(State.db st) ~phase targets in
  ok ()



