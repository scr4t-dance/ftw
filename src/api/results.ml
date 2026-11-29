
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Helpers *)
(* ************************************************************************* *)

let find_ev ~st ?ev comp =
  match ev with
  | Some ev -> ok ev
  | None -> Db.Event.get ~st:(State.db st) (Lib.Competition.event comp)

(* Results getters *)
(* ************************************************************************* *)

let find ~st ?user = function
  | `Competition (ev, comp) ->
    let* ev = find_ev ~st ?ev comp in
    let* () = Permission.ensure ~st ?user (View_comp { ev; comp; }) in
    let l = Db.Results.find ~st:(State.db st) (`Competition comp) in
    ok l

(* Results setters *)
(* ************************************************************************* *)

(* Results computation *)
(* ************************************************************************* *)

