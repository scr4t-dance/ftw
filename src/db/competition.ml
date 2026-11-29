
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Ftw_core import *)
(* ************************************************************************* *)

open Lib.Competition

type status = Lib.Competition.status =
 | Setup
 | Registration
 | Distribution
 | Progress
 | Finished
 [@@deriving enum]


(* DB interaction *)
(* ************************************************************************* *)

let db = State.Main

let () =
  State.add_init ~name:"competition" (fun st ->
      State.exec ~db ~st {|
        CREATE TABLE IF NOT EXISTS competitions (
          id INTEGER PRIMARY KEY,
          event INTEGER REFERENCES events(id),
          status INTEGER,
          public INTEGER,
          name TEXT,
          kind INTEGER REFERENCES competition_kinds(id),
          category INTEGER REFERENCES competition_categories(id),
          num_leaders INTEGER,
          num_followers INTEGER,
          num_switchs INTEGER,
          check_divs INTEGER
        )
    |})

let conv =
  Conv.mk
    Sqlite3_utils.Ty.[int; int; int; int; text; int; int; int; int; int; int; ]
    (fun id event status public name kind category n_leaders n_follows n_switchs check_divs ->
       let* status =
         match status_of_enum status with
         | Some status -> ok status
         | None -> err @@ Conv.Error (msg "Failed to convert enum to status: %d" status)
       in
      let public = public <> 0 in
      let check_divs = Bool.of_int check_divs in
      let kind = Kind.of_int kind in
      let category = Category.of_int category in
      ok @@ mk ~id ~event ~status ~public ~name ~kind ~category ~n_leaders ~n_follows ~n_switchs ~check_divs ())

let get ~st id =
  let@? () = __POS__ %> msg "Fetching competition %a" Lib.Id.print id in
  State.query_one_where ~st ~db ~p:Id.p ~conv
    {| SELECT * FROM competitions WHERE id = ? |} id

let from_event ~st event_id =
  let@? () = __POS__ %> msg "Fetching all competitions for event %a" Lib.Id.print event_id in
  Result.List.all @@ State.query_list_where ~st ~db ~p:Id.p ~conv
    {| SELECT * FROM competitions WHERE event = ? |} event_id

let ids_from_event ~st event_id =
  let@? () = __POS__ %> msg "Fetching all competitions ids for event %a" Lib.Id.print event_id in
  ok @@ State.query_list_where ~st ~db ~p:Id.p ~conv:Id.conv
    {| SELECT id FROM competitions WHERE event = ? |} event_id

let create ~st
    ~event_id ~status ~public ?(check_divs=true)
    ~name ~kind ~category ~n_leaders ~n_follows ~n_switchs
    () =
  let@? () = __POS__ %> msg "Creating new competition" in
  State.insert ~st ~db ~ty:Db.Ty.[ int; int; int; text; int; int; int; int; int; int ]
    {| INSERT INTO competitions
       (event, status, public, name, kind, category, num_leaders, num_followers, num_switchs, check_divs)
       VALUES (?,?,?,?,?,?,?,?,?,?) |}
    event_id (status_to_enum status) (if public then 1 else 0) name (Kind.to_int kind) (Category.to_int category)
    n_leaders n_follows n_switchs (Bool.to_int check_divs);
  (* TODO: try and get the id of the new competition from the insert statement above,
     rather than using a new query *)
  let* t =
    State.query_one_where ~st ~db ~p:Db.Ty.[ int; text; int; int; ] ~conv
      {| SELECT * FROM competitions WHERE event=? AND name=? AND kind=? AND category=? |}
      event_id name (Kind.to_int kind) (Category.to_int category)
  in
  Logs.debug ~src:State.src (fun k->k "Competition created with id %d" (id t));
  ok @@ t

let update ~st t =
  let@? () = __POS__ %> msg "Updating event %a" Lib.Id.print (event t) in
  ok @@ State.insert ~st ~db ~ty:Db.Ty.[ int; int; int; text; int; int; int; int; int; int; int ]
    {| UPDATE competitions SET
       event = ?, status = ?, public = ?, name = ?, kind = ?, category = ?,
       num_leaders = ?, num_followers = ?, num_switchs = ?, check_divs = ?
      WHERE id = ? |}
      (event t) (status_to_enum (status t)) (if public t then 1 else 0)
      (name t) (Kind.to_int (kind t)) (Category.to_int (category t))
      (n_leaders t) (n_follows t) (n_switchs t) (Bool.to_int (check_divs t)) (id t)

let import ~st ~id:comp_id ~status ~public
    ~event_id ?(check_divs=true)
    ~name ~kind ~category
    ~n_leaders ~n_follows ~n_switchs
    () =
  let@? () = __POS__ %> msg "Importing event" in
  let open Db.Ty in
  ok @@ State.insert ~st ~db ~ty:[ int; int; int; int; text; int; int; int; int; int; int ]
    {| INSERT INTO competitions
       (id, status, public, event, name, kind, category, num_leaders, num_followers, num_switchs, check_divs)
       VALUES (?,?,?,?,?,?,?,?,?,?,?) |}
    comp_id (status_to_enum status) (if public then 1 else 0) event_id name (Kind.to_int kind) (Category.to_int category)
    n_leaders n_follows n_switchs (Bool.to_int check_divs)

(* TODO: move this function to `phase.ml` *)
let phases ~st comp =
  let@? () = __POS__ %> msg "Fetching phases for competition %a" Lib.Id.print (id comp) in
  let l =
    State.query_list_where ~st ~db ~p:Id.p ~conv:Phase.conv
      {| SELECT * FROM phases WHERE competition_id = ? |} (id comp)
  in
  let* l = Result.List.all l in
  ok @@ List.sort (fun comp1 comp2 -> Lib.Round.compare (Lib.Phase.round comp1) (Lib.Phase.round comp2)) l

(* TODO: move this function to `phase.ml` *)
let round ~st comp round =
  let@? () = __POS__ %> msg "Fetching %a for competition %a" Lib.Round.print round Lib.Id.print (id comp) in
  let* l = phases ~st comp in
  ok @@ List.find_opt (fun phase -> Lib.Round.equal round (Lib.Phase.round phase)) l

