
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Event getters *)
(* ************************************************************************* *)

let get ~st ?user id =
  let* ev = Db.Event.get ~st:(State.db st) id in
  let* () = Permission.ensure ~st ?user (View_event { ev }) in
  ok ev

let list_before ~st ?user:_ ~n id_opt =
  (* event ids are not considered as information needing permissions to
     access, since they do not carry much information *)
  Db.Event.list_before ~st:(State.db st) ~n id_opt

let list ~st ?user:_ () =
  Db.Event.list ~st:(State.db st)

let competitions ~st ?user:_ ev =
  (* if the user has got the event (and not just the event id), we'll
     assume it has the right to see the event itself.
     That being said, this might not hold in the future, if/when the api
     is served as a json REST api, where only the event id would be
     provided. *)
  Db.Competition.ids_from_event ~st:(State.db st) (Lib.Event.id ev)

let promotions ~st ?user ev =
  let* () = Permission.ensure ~st ?user (View_event { ev }) in
  let l = Db.Promotion.find ~st:(State.db st) (`Event ev) in
  ok l


(* Event setters *)
(* ************************************************************************* *)

let create ~st ?user ~name ~short_name ~start_date ~end_date ~public ~status () =
  let* () = Permission.ensure ~st ?user Create_event in
  let* id =
    Db.Event.create ~st:(State.db st)
      ~name ~short_name ~start_date ~end_date ~public ~status
  in
  ok id

let update ~st ?user ev =
  let* () = Permission.ensure ~st ?user (Edit_event { ev }) in
  let* () = Db.Event.update ~st:(State.db st) ev in
  ok ()

