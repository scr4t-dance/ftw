
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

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


(* Panel getters *)
(* ************************************************************************* *)

let get ~st ?user ?ev ?comp phase =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_phase { ev; comp; phase; }) in
  let panel = Db.Judge.get ~st:(State.db st) ~phase:(Lib.Phase.id phase) in
  ok panel


(* Panel setters *)
(* ************************************************************************* *)

