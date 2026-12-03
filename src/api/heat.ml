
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

let get ~st ?user ?ev ?comp phase =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_phase { ev; comp; phase; }) in
  let heat = Db.Heat.get ~st:(State.db st) ~comp ~phase in
  ok heat

let get_one ~st ?user ?ev ?comp ~phase target_id =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_phase { ev; comp; phase; }) in
  let target = Db.Heat.get_one ~st:(State.db st) target_id in
  ok target

let get_map ~st ?user ?ev ?comp phase =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_phase { ev; comp; phase; }) in
  let map = Db.Heat.get_map ~st:(State.db st) ~phase in
  ok map


(* Heat setters *)
(* ************************************************************************* *)

let init ~st ?user ?ev ?comp ~phase targets =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_phase { ev; comp; phase; }) in
  let _ = Db.Heat.init ~st:(State.db st) ~phase targets in
  ok ()

let delete_one ~st ?user ?ev ?comp ~phase target_id =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_phase { ev; comp; phase; }) in
  let () = Db.Heat.delete_one ~st:(State.db st) target_id in
  ok ()

let add_couple ~st ?user ?ev ?comp ~phase ~heat ~leader ~follower () =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_phase { ev; comp; phase; }) in
  let _ =
    Db.Heat.add_couple
      ~st:(State.db st) ~phase:(Lib.Phase.id phase)
      ~heat ~leader ~follower
  in
  ok ()


let regen ~st ?user ?ev ?comp ~phase (min, max, early, late) =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_phase { ev; comp; phase; }) in
  let heat = Db.Heat.get ~st:(State.db st) ~comp ~phase in
  let forbidden_pairs = Db.Forbidden.get ~st:(State.db st) ~event:(Lib.Event.id ev) in
  match Lib.Competition.kind comp, Lib.Phase.round phase with
  | Switch_JJ, _ ->
    let () =
      Db.Heat.regen_switchs ~tries:1000
        ~st:(State.db st) ~phase:(Lib.Phase.id phase) ~forbidden_pairs
        ~min ~max ~early ~late heat
    in
    ok ()
  | Jack_and_Jill, _
  | High_low _, Prelims ->
    let () =
      Db.Heat.regen_singles ~tries:1000
        ~st:(State.db st) ~phase:(Lib.Phase.id phase) ~forbidden_pairs
        ~min ~max ~early ~late heat
    in
    ok ()
  | High_low _, _
  | Strictly, _
  | Routine, _ ->
    let () =
      Db.Heat.regen_couples ~tries:1000
        ~st:(State.db st) ~phase:(Lib.Phase.id phase)
        ~min ~max ~early ~late heat
    in
    ok ()
  | Triple_threat, _ ->
    let () =
      Db.Heat.regen_trouples ~tries:1000
        ~st:(State.db st) ~phase:(Lib.Phase.id phase)
        ~min ~max ~early ~late heat
    in
    ok ()

