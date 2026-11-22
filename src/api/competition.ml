
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* helpers *)
(* ************************************************************************* *)

let find_ev ~st ?ev comp =
  match ev with
  | Some ev -> ok ev
  | None -> Db.Event.get ~st:(State.db st) (Lib.Competition.event comp)


(* Competition getters *)
(* ************************************************************************* *)

let get ~st ?user ?ev id =
  let* comp = Db.Competition.get ~st:(State.db st) id in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_comp { ev; comp; }) in
  ok comp

(* Competition setters *)
(* ************************************************************************* *)

let update ~st ?user ?ev comp =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_comp { ev; comp; }) in
  let* () = Db.Competition.update ~st:(State.db st) comp in
  ok ()

