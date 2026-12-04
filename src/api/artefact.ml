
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

(* Artefact setters *)
(* ************************************************************************* *)

let set ~st ?user ?ev ?comp ~phase judge l =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_artefacts { ev; comp; phase; judge; }) in
  let () =
    Db.Artefact.clear ~st:(State.db st)
      ~phase:(Lib.Phase.id phase) ~judge:(Lib.Dancer.id judge)
  in
  List.iter (fun (target, artefact) ->
      Db.Artefact.set ~st:(State.db st)
        ~judge:(Lib.Dancer.id judge) ~target artefact
    ) l;
  ok ()


(* Artefact getters *)
(* ************************************************************************* *)

let get_map ~st ?user ?ev ?comp phase =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_artefacts { ev; comp; phase; }) in
  let add_map ~descr map judge targets =
    List.fold_left (fun map target ->
        match Db.Artefact.get ~st:(State.db st) ~descr ~judge  ~target with
        | exception Not_found -> map
        | artefact -> Lib.Id.Map.add target artefact map
      ) map targets
  in
  let add_judge ~head ~targets acc judge =
    let descr =
      if head
      then Lib.Phase.head_judge_artefact_descr phase
      else Lib.Phase.judge_artefact_descr phase
    in
    Lib.Id.Map.update judge (function
        | None -> Some (add_map ~descr Lib.Id.Map.empty judge targets)
        | Some map -> Some (add_map ~descr map judge targets)
      ) acc
  in
  let add_head ~targets acc = function
    | None -> acc
    | Some h -> add_judge ~head:true ~targets acc h
  in
  let* map =
    match Db.Heat.get ~st:(State.db st) ~comp ~phase,
          Db.Judge.get ~st:(State.db st) ~phase:(Lib.Phase.id phase) with
    | Switch switch, Switch panel ->
      let _map, targets = Db.Heat.all_switch_judgement_targets switch in
      ok @@ List.fold_left
        (add_judge ~head:false ~targets)
        (add_head ~targets Lib.Id.Map.empty panel.head) panel.dancers
    | Switch switch, Couples panel ->
      let map = Db.Heat.all_switch_couple_judgement_targets switch in
      let targets = Lib.Id.Map.bindings map |> List.map fst in
      ok @@ List.fold_left
        (add_judge ~head:false ~targets)
        (add_head ~targets Lib.Id.Map.empty panel.head) panel.couples

    | Regular reg, Singles panel ->
      let _map, leaders, follows = Db.Heat.all_single_judgement_targets reg in
      let acc = add_head ~targets:(leaders @ follows) Lib.Id.Map.empty panel.head in
      let acc =
        List.fold_left (add_judge ~head:false ~targets:leaders) acc panel.leaders
      in
      let acc =
        List.fold_left (add_judge ~head:false ~targets:follows) acc panel.followers
      in
      ok acc
    | Regular reg, Couples panel ->
      let map = Db.Heat.all_couple_judgement_targets reg in
      let targets = Lib.Id.Map.bindings map |> List.map fst in
      ok @@ List.fold_left
        (add_judge ~head:false ~targets)
        (add_head ~targets Lib.Id.Map.empty panel.head) panel.couples
    | Trouples reg, Trouples panel ->
      let map = Db.Heat.all_trouple_judgement_targets reg in
      let targets = Lib.Id.Map.bindings map |> List.map fst in
      ok @@ List.fold_left
        (add_judge ~head:false ~targets)
        (add_head ~targets Lib.Id.Map.empty panel.head) panel.trouples
    | _ ->
      err @@ Lib.Error.Internal (msg "Foobar !!")
  in
  ok map

