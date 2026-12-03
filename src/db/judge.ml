
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Ftw_core import *)
(* ************************************************************************* *)

open Lib.Judge

(* Serialization *)
(* ************************************************************************* *)

let switch_to_toml { dancers; head; } =
  Otoml.inline_table (
    ("dancers", Otoml.array (List.map Id.to_toml dancers)) ::
    (match head with
     | None -> []
     | Some id -> ["head", Id.to_toml id])
  )

let switch_of_toml t =
  let head = Otoml.find_opt t Id.of_toml ["head"] in
  let dancers = Otoml.find_exn t (Otoml.get_array Id.of_toml) ["dancers"] in
  { head; dancers }

let singles_to_toml { leaders; followers; head; } =
  Otoml.inline_table (
    ("leaders", Otoml.array (List.map Id.to_toml leaders)) ::
    ("followers", Otoml.array (List.map Id.to_toml followers)) ::
    (match head with
     | None -> []
     | Some id -> ["head", Id.to_toml id])
  )

let singles_of_toml t =
  let head = Otoml.find_opt t Id.of_toml ["head"] in
  let leaders = Otoml.find_exn t (Otoml.get_array Id.of_toml) ["leaders"] in
  let followers = Otoml.find_exn t (Otoml.get_array Id.of_toml) ["followers"] in
  { head; leaders; followers; }

let couples_to_toml { couples; head; } =
  Otoml.inline_table (
    ("couples", Otoml.array (List.map Id.to_toml couples)) ::
    (match head with
     | None -> []
     | Some id -> ["head", Id.to_toml id])
  )

let couples_of_toml t =
  let head = Otoml.find_opt t Id.of_toml ["head"] in
  let couples = Otoml.find_exn t (Otoml.get_array Id.of_toml) ["couples"] in
  { head; couples; }

let trouples_to_toml { trouples; head; } =
  Otoml.inline_table (
    ("trouples", Otoml.array (List.map Id.to_toml trouples)) ::
    (match head with
     | None -> []
     | Some id -> ["head", Id.to_toml id])
  )

let trouples_of_toml t =
  let head = Otoml.find_opt t Id.of_toml ["head"] in
  let trouples = Otoml.find_exn t (Otoml.get_array Id.of_toml) ["trouples"] in
  { head; trouples; }

let panel_to_toml = function
  | Switch switch ->
    Otoml.array [Otoml.string "Switch"; switch_to_toml switch]
  | Singles singles ->
    Otoml.array [Otoml.string "Singles"; singles_to_toml singles]
  | Couples couples ->
    Otoml.array [Otoml.string "Couples"; couples_to_toml couples]
  | Trouples trouples ->
    Otoml.array [Otoml.string "Trouples"; trouples_to_toml trouples]

let panel_of_toml t =
  match Otoml.get_array Otoml.get_value t with
  | cstr :: payload ->
    begin match Otoml.get_string cstr, payload with
      | "Switch", [switch] -> Switch (switch_of_toml switch)
      | "Singles", [singles] -> Singles (singles_of_toml singles)
      | "Couples", [couples] -> Couples (couples_of_toml couples)
      | "Trouples", [trouples] -> Trouples (trouples_of_toml trouples)
      | s, _ -> raise (Otoml.Type_error ("Not a valid judge panel for constructor : " ^ s))
    end
  | _ -> raise (Otoml.Type_error ("Not a valid judge panel"))


(* DB interaction *)
(* ************************************************************************* *)

let db = State.Main

let () =
  State.add_init ~name:"judge" (fun st ->
      State.exec ~st ~db {|
        CREATE TABLE IF NOT EXISTS judges (
          judge_id INTEGER REFERENCES dancers(id),
          phase_id INTEGER REFERENCES phases(id),
          judging INTEGER REFERENCES judging_names(id),

          PRIMARY KEY(judge_id, phase_id)
        )
      |})

let parse l =
  let rec switch acc = function
    | [] -> Switch acc
    | (judge_id, Lib.Judging.Switchers) :: r ->
      switch { acc with dancers = judge_id :: acc.dancers; } r
    | (judge_id, Head { targets = `Switchers }) :: r ->
      begin match acc.head with
        | None -> switch { acc with head = Some judge_id } r
        | Some _ -> failwith "multiple head judges"
      end
    | _ -> failwith "mismatch judging"
  in
  let rec singles acc = function
    | [] -> Singles acc
    | (judge_id, Lib.Judging.Leaders) :: r ->
      singles { acc with leaders = judge_id :: acc.leaders; } r
    | (judge_id, Lib.Judging.Followers) :: r ->
      singles { acc with followers = judge_id :: acc.followers; } r
    | (judge_id, Head { targets = `Singles }) :: r ->
      begin match acc.head with
        | None -> singles { acc with head = Some judge_id; } r
        | Some _ -> failwith "multiple head judges"
      end
    | _ ->
      failwith "mismatched judging for phase"
  in
  let rec couples acc = function
    | [] -> Couples acc
    | (judge_id, Lib.Judging.Couples) :: r ->
      couples { acc with couples = judge_id :: acc.couples; } r
    | (judge_id, Head { targets = `Couples }) :: r ->
      begin match acc.head with
        | None -> couples { acc with head = Some judge_id; } r
        | Some _ -> failwith "multiple head judges"
      end
    | _ ->
      failwith "mismatched judging for phase"
  in
  let rec trouples acc = function
    | [] -> Trouples acc
    | (judge_id, Lib.Judging.Trouples) :: r ->
      trouples { acc with trouples = judge_id :: acc.trouples; } r
    | (judge_id, Head { targets = `Trouples }) :: r ->
      begin match acc.head with
        | None -> trouples { acc with head = Some judge_id; } r
        | Some _ -> failwith "multiple head judges"
      end
    | _ ->
      failwith "mismatched judging for phase"
  in
  let aux l = function
    (* defaults to single when nothing is provided
       TODO: raise an Error ? *)
    | [] -> singles { leaders = []; followers = []; head = None; } []
    | (_, Lib.Judging.Switchers) :: _
    | (_, Lib.Judging.Head { targets = `Switchers }) :: _ ->
      switch { dancers = []; head = None; } l
    | (_, (Lib.Judging.Leaders | Lib.Judging.Followers)) :: _
    | (_, Lib.Judging.Head { targets = `Singles }) :: _ ->
      singles { leaders = []; followers = []; head = None; } l
    | (_, Lib.Judging.Couples) :: _
    | (_, Lib.Judging.Head { targets = `Couples }) :: _ ->
      couples { couples = []; head = None; } l
    | (_, Lib.Judging.Trouples) :: _
    | (_, Lib.Judging.Head { targets = `Trouples }) :: _ ->
      trouples { trouples = []; head = None; } l
  in
  aux l l

let get ~st ~phase =
  let conv =
    Conv.mk Db.Ty.[int; int]
      (fun judge_id judging -> (judge_id, Judging.of_int judging))
  in
  let l =
    State.query_list_where ~st ~db ~p:Id.p ~conv
      {| SELECT judge_id, judging FROM judges WHERE phase_id = ? |}
      phase
  in
  parse l

let clear ~st ~phase =
  State.insert ~st ~db ~ty:Id.p
    {| DELETE FROM judges WHERE phase_id = ? |} phase

let set_aux ~st ~phase ~judging judge_id =
  let judging = Judging.to_int judging in
  State.insert ~st ~db ~ty:Db.Ty.[int;int;int]
    {| INSERT INTO judges(judge_id,phase_id,judging)  VALUES (?,?,?) |}
    judge_id phase judging

let set ~st ~phase panel =
  Logs.debug (fun k->k "setting judge panel %a : %a" Lib.Id.print phase (print Lib.Id.print) panel);
  let check_list judged = function
    | [] -> failwith ("empty list of judges for " ^ judged)
    | _ :: _ -> ()
  in
  match panel with
  | Switch { dancers; head; } ->
    check_list "dancers" dancers;
    clear ~st ~phase;
    List.iter (set_aux ~st ~phase ~judging:Switchers) dancers;
    Option.iter (set_aux ~st ~phase ~judging:(Head { targets = `Switchers; })) head
  | Singles { leaders; followers; head; } ->
    check_list "leaders" leaders;
    check_list "followers" followers;
    clear ~st ~phase;
    List.iter (set_aux ~st ~phase ~judging:Leaders) leaders;
    List.iter (set_aux ~st ~phase ~judging:Followers) followers;
    Option.iter (set_aux ~st ~phase ~judging:(Head { targets = `Singles; })) head
  | Couples { couples; head; } ->
    check_list "couples" couples;
    clear ~st ~phase;
    List.iter (set_aux ~st ~phase ~judging:Couples) couples;
    Option.iter (set_aux ~st ~phase ~judging:(Head { targets = `Couples })) head
  | Trouples { trouples; head; } ->
    check_list "trouples" trouples;
    clear ~st ~phase;
    List.iter (set_aux ~st ~phase ~judging:Trouples) trouples;
    Option.iter (set_aux ~st ~phase ~judging:(Head { targets = `Trouples })) head


