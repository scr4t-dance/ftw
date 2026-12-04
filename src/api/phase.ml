
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

open Lib.Phase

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


(* Phase getters *)
(* ************************************************************************* *)

let get ~st ?user ?ev ?comp id =
  let* phase = Db.Phase.get ~st:(State.db st) id in
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (View_phase { ev; comp; phase; }) in
  ok phase


(* Phase setters *)
(* ************************************************************************* *)

let clear_and_delete ~st ?user ?ev ?comp phase =
  (* TODO: check that there are no artefacts or other data related to
     the phase ? or delete them also ? though that seems dangerous *)
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_comp { ev; comp; }) in
  let () = Db.Judge.clear ~st:(State.db st) ~phase:(Lib.Phase.id phase) in
  let* () = Db.Phase.delete ~st:(State.db st) (Lib.Phase.id phase) in
  ok ()

let update ~st ?user ?ev ?comp phase =
  let* comp = find_comp ~st ?comp phase in
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Edit_phase { ev; comp; phase; }) in
  let* () = Db.Phase.update ~st:(State.db st) phase in
  ok ()



(* Phase ranking *)
(* ************************************************************************* *)

module Ranking = struct

  (* TODO: redactor code to extract `Ranking.Matrix` into a standalong
     structure/file, to gold all artefacts for a phase, so that this function
     can take a matrix and phase as argument, and then be in `lib` *)

  let compute ~st ~comp ~phase =
    let ranking_algorithm = ranking_algorithm phase in
    let get_artefact ~head ~judge ~target =
      let descr =
        if (Option.equal Lib.Id.equal) (Some judge) head
        then head_judge_artefact_descr phase
        else judge_artefact_descr phase
      in
      try Some (Db.Artefact.get ~st ~judge ~target ~descr)
      with Not_found -> None
    in
    match Db.Heat.get ~st ~comp ~phase, Db.Judge.get ~st ~phase:(id phase) with
    | Switch switch, Switch panel ->
      let _map, switchs = Db.Heat.all_switch_judgement_targets switch in
      let switchs =
        Lib.Ranking.Algorithm.compute
          ~judges:panel.dancers
          ~head:panel.head
          ~targets:switchs
          ~get_artefact:(get_artefact ~head:panel.head)
          ~get_bonus:(Db.Bonus.get ~st)
          ~t:ranking_algorithm
      in
      Any (Switchs { switchs; })
    | Switch switch, Couples panel ->
      let map = Db.Heat.all_switch_couple_judgement_targets switch in
      let targets = Lib.Id.Map.bindings map |> List.map fst in
      let couples =
        Lib.Ranking.Algorithm.compute
          ~judges:panel.couples
          ~head:panel.head
          ~targets
          ~get_artefact:(get_artefact ~head:panel.head)
          ~get_bonus:(Db.Bonus.get ~st)
          ~t:ranking_algorithm
      in
      Any (Couples { couples; })
    | Regular reg, Singles panel ->
      let _map, leaders, follows = Db.Heat.all_single_judgement_targets reg in
      let leaders =
        Lib.Ranking.Algorithm.compute
          ~judges:panel.leaders
          ~head:panel.head
          ~targets:leaders
          ~get_artefact:(get_artefact ~head:panel.head)
          ~get_bonus:(Db.Bonus.get ~st)
          ~t:ranking_algorithm
      in
      let follows =
        Lib.Ranking.Algorithm.compute
          ~judges:panel.followers
          ~head:panel.head
          ~targets:follows
          ~get_artefact:(get_artefact ~head:panel.head)
          ~get_bonus:(Db.Bonus.get ~st)
          ~t:ranking_algorithm
      in
      Any (Singles { leaders; follows; })
    | Regular reg, Couples panel ->
      let map = Db.Heat.all_couple_judgement_targets reg in
      let targets = Lib.Id.Map.bindings map |> List.map fst in
      let couples =
        Lib.Ranking.Algorithm.compute
          ~judges:panel.couples
          ~head:panel.head
          ~targets
          ~get_artefact:(get_artefact ~head:panel.head)
          ~get_bonus:(Db.Bonus.get ~st)
          ~t:ranking_algorithm
      in
      Any (Couples { couples; })
    | Trouples trouples, Trouples panel ->
      let map = Db.Heat.all_trouple_judgement_targets trouples in
      let targets = Lib.Id.Map.bindings map |> List.map fst in
      let trouples =
        Lib.Ranking.Algorithm.compute
          ~judges:panel.trouples
          ~head:panel.head
          ~targets
          ~get_artefact:(get_artefact ~head:panel.head)
          ~get_bonus:(Db.Bonus.get ~st)
          ~t:ranking_algorithm
      in
      Any (Trouples { trouples; })
    | _ -> assert false (* TODO: fix this *)

  let targets_in_range any n m =
    let aux acc (_rank, target) = target :: acc in
    match any with
    | Any Switchs { switchs; } ->
      let switchs = Lib.Ranking.Res.ranking switchs in
      begin match Lib.Ranking.One.range switchs n m with
        | Some switchs -> Some (Array.fold_left aux [] switchs)
        | _ -> None
      end
    | Any Singles { leaders; follows; } ->
      let leaders = Lib.Ranking.Res.ranking leaders in
      let follows = Lib.Ranking.Res.ranking follows in
      begin match Lib.Ranking.One.range leaders n m, Lib.Ranking.One.range follows n m with
        | Some leaders, Some follows ->
          Some (Array.fold_left aux (Array.fold_left aux [] leaders) follows)
        | _ -> None
      end
    | Any Couples { couples } ->
      let couples = Lib.Ranking.Res.ranking couples in
      begin match Lib.Ranking.One.range couples n m with
        | Some couples -> Some (Array.fold_left aux [] couples)
        | _ -> None
      end
    | Any Trouples { trouples } ->
      let trouples = Lib.Ranking.Res.ranking trouples in
      begin match Lib.Ranking.One.range trouples n m with
        | Some trouples -> Some (Array.fold_left aux [] trouples)
        | _ -> None
      end

end
