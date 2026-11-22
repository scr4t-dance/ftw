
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


