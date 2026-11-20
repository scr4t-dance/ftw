
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Ftw_core import *)
(* ************************************************************************* *)

open Ftw_lib.Phase

type status = Lib.Phase.status =
  | Inactive
  | Setup
  | Progress
  | Scoring
  | Finished
[@@deriving enum]


(* Basic DB interaction *)
(* ************************************************************************* *)

let db = State.Main

let () =
  State.add_init ~name:"phase" (fun st ->
      State.exec ~st ~db {|
        CREATE TABLE IF NOT EXISTS phases (
          id INTEGER PRIMARY KEY,
          competition_id INT REFERENCES competitions(id),
          round INTEGER REFERENCES round_names(id),
          status INTEGER,
          judge_artefact_descr TEXT,
          head_judge_artefact_descr TEXT,
          ranking_algorithm TEXT,
          UNIQUE(competition_id, round)
        )
      |}
    )

let conv =
  Conv.mk
    Sqlite3_utils.Ty.[int; int; int; int; text; text; text]
    (fun id comp round status
      judge_artefact_descr head_judge_artefact_descr ranking_algorithm ->
      let status = Option.get @@ status_of_enum status in
      let round = Round.of_int round in
      let* ranking_algorithm =
        let@? () = __POS__ %> msg "Converting ranking algorithm" in
        Misc.Json.of_string_res ranking_algorithm ~jsont:Lib.Ranking.Algorithm.jsont
      in
      let* judge_artefact_descr =
        let@? () = __POS__ %> msg "Converting judge artefact descr" in
        Misc.Json.of_string_res judge_artefact_descr ~jsont:Lib.Artefact.Descr.jsont
      in
      let* head_judge_artefact_descr =
        let@? () = __POS__ %> msg "Converting head judge artefact descr" in
        Misc.Json.of_string_res head_judge_artefact_descr ~jsont:Lib.Artefact.Descr.jsont
      in
      ok @@ mk
        ~id ~comp ~round ~status ~ranking_algorithm
        ~judge_artefact_descr ~head_judge_artefact_descr)

let get ~st id =
  let@? () = __POS__ %> msg "Fetching phase %a" Lib.Id.print id in
  State.query_one_where ~st ~db ~conv ~p:Id.p
    {|SELECT * FROM phases WHERE id=?|} id

let create
    ~st competition_id round ~status
    ~ranking_algorithm
    ~judge_artefact_descr
    ~head_judge_artefact_descr
  =
  let@? () = __POS__ %> msg "Creating new phase" in
  let round = Round.to_int round in
  let status = status_to_enum status in
  let* ranking_algorithm =
    Misc.Json.to_string_res ranking_algorithm
      ~jsont:Lib.Ranking.Algorithm.jsont
  in
  let* judge_artefact_descr =
    Misc.Json.to_string_res judge_artefact_descr
      ~jsont:Lib.Artefact.Descr.jsont
  in
  let* head_judge_artefact_descr =
    Misc.Json.to_string_res head_judge_artefact_descr
      ~jsont:Lib.Artefact.Descr.jsont
  in
  let open Sqlite3_utils.Ty in
  State.insert ~st ~db ~ty:[int; int; int; text; text; text]
    {|INSERT INTO phases (competition_id,round,status,judge_artefact_descr,
                          head_judge_artefact_descr,ranking_algorithm)
      VALUES (?,?,?,?,?,?)|}
    competition_id round status
    judge_artefact_descr
    head_judge_artefact_descr
    ranking_algorithm;
  State.query_one_where ~st ~db ~conv ~p:[int; int]
    {| SELECT * FROM phases WHERE competition_id=? AND round=? |}
    competition_id round

let update ~st t =
  let@? () = __POS__ %> msg "Updating phase %a" Lib.Id.print (id t) in
  let status = status_to_enum (status t) in
  let* ranking_algorithm =
    Misc.Json.to_string_res (ranking_algorithm t)
      ~jsont:Lib.Ranking.Algorithm.jsont
  in
  let* judge_artefact_descr =
    Misc.Json.to_string_res (judge_artefact_descr t)
      ~jsont:Lib.Artefact.Descr.jsont
  in
  let* head_judge_artefact_descr =
    Misc.Json.to_string_res (head_judge_artefact_descr t)
      ~jsont:Lib.Artefact.Descr.jsont
  in
  ok @@ State.insert ~st ~db ~ty:Db.Ty.[int; text; text; text; int]
    {|
      UPDATE phases SET
        status = ?,
        judge_artefact_descr = ?,
        head_judge_artefact_descr = ?,
        ranking_algorithm = ?
      WHERE id=?
    |}
    status
    judge_artefact_descr head_judge_artefact_descr
    ranking_algorithm (id t)

let delete ~st id_phase =
  let@? () = __POS__ %> msg "Deleting phase %a" Lib.Id.print id_phase in
  ok @@ State.insert ~st ~db ~ty:Db.Ty.[int]
    {| DELETE FROM phases
        WHERE id=?|} id_phase


(* Phase ranking *)
(* ************************************************************************* *)

type ('kind, 'target) ranking =
  | Singles : {
      leaders : 'target Lib.Ranking.Res.t;
      follows : 'target Lib.Ranking.Res.t;
    } -> (Lib.Target.single, 'target) ranking
  | Couples : {
      couples : 'target Lib.Ranking.Res.t;
    } -> (Lib.Target.couple, 'target) ranking

type 'target any_ranking = Any : (_, 'target) ranking -> 'target any_ranking

let ranking ~st ~phase =
  let ranking_algorithm = ranking_algorithm phase in
  let get_artefact ~head ~judge ~target =
    let descr =
      if (Option.equal Lib.Id.equal) (Some judge) head
      then head_judge_artefact_descr phase
      else judge_artefact_descr phase
    in
    try Some (Artefact.get ~st ~judge ~target ~descr)
    with Not_found -> None
  in
  match Heat.get ~st ~phase:(id phase), Judge.get ~st ~phase:(id phase) with
  | Regular reg, Singles panel ->
    let _map, leaders, follows = Heat.all_single_judgement_targets reg in
    let leaders =
      Lib.Ranking.Algorithm.compute
        ~judges:panel.leaders
        ~head:panel.head
        ~targets:leaders
        ~get_artefact:(get_artefact ~head:panel.head)
        ~get_bonus:(Bonus.get ~st)
        ~t:ranking_algorithm
    in
    let follows =
      Lib.Ranking.Algorithm.compute
        ~judges:panel.followers
        ~head:panel.head
        ~targets:follows
        ~get_artefact:(get_artefact ~head:panel.head)
        ~get_bonus:(Bonus.get ~st)
        ~t:ranking_algorithm
    in
    Any (Singles { leaders; follows; })
  | Regular reg, Couples panel ->
    let map = Heat.all_couple_judgement_targets reg in
    let targets = Lib.Id.Map.bindings map |> List.map fst in
    let couples =
      Lib.Ranking.Algorithm.compute
        ~judges:panel.couples
        ~head:panel.head
        ~targets
        ~get_artefact:(get_artefact ~head:panel.head)
        ~get_bonus:(Bonus.get ~st)
        ~t:ranking_algorithm
    in
    Any (Couples { couples; })

let map_ranking ~targets ~judges r =
  match r with
  | Any Singles {leaders;follows} ->
    Any (Singles {
      leaders = Lib.Ranking.Res.map ~targets ~judges leaders;
      follows = Lib.Ranking.Res.map ~targets ~judges follows;
    })
  | Any Couples {couples} ->
    Any (Couples {
      couples = Lib.Ranking.Res.map ~targets ~judges couples;
    })

let iteri ~targets ~judges r =
  match r with
  | Any Singles {leaders;follows} ->
    Lib.Ranking.Res.iteri ~targets ~judges leaders;
    Lib.Ranking.Res.iteri ~targets ~judges follows
  | Any Couples {couples} ->
    Lib.Ranking.Res.iteri ~targets ~judges couples

let targets_in_range any n m =
  let aux acc (_rank, target) = target :: acc in
  match any with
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
