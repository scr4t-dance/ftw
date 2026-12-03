
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open Lib.Misc.Result

let src = Logs.Src.create "ftw.import"

(* Judges *)
(* ************************************************************************* *)

type judge =
  | Bonus
  | Head of Lib.Judge.id
  | Judge of Lib.Judge.id

let split_judge_list l =
  let judges, head =
    CCList.partition_filter_map (function
        | Bonus -> `Drop
        | Judge id -> `Left id
        | Head id -> `Right id
      ) l
  in
  match head with
  | [] -> judges, None
  | [id] -> judges, Some id
  | _ -> assert false

let make_singles_panel leader_judges follow_judges =
  let leaders, head = split_judge_list leader_judges in
  let followers, head' = split_judge_list follow_judges in
  assert (Option.equal Lib.Id.equal head head');
  Lib.Judge.Singles { leaders; followers; head; }

let make_couples_panel judges =
  let couples, head = split_judge_list judges in
  Lib.Judge.Couples { couples; head; }


(* Bibs, TSV & parsing helpers *)
(* ************************************************************************* *)

let extract_bib s =
  let s = String.trim s in
  if s = "" then None
  else begin
    let s =
      if String.starts_with ~prefix:"#" s
      then String.sub s 1 (String.length s - 1)
      else s
    in
    match int_of_string (String.trim s) with
    | 0 -> None
    | bib -> Some bib
  end

let extract_bib' s =
  match String.split_on_char ' ' s with
  | bib :: _ ->
    begin match extract_bib bib with
      | Some bib -> bib
      | None -> assert false
    end
  | _ -> assert false

let split_tsv_line ?(comments=true) s =
  match (* String.trim *) s with
  | "" -> None
  | _ ->
    if comments && s.[0] = '#' then None
    else Some (String.split_on_char '\t' s)

let split_tsv ?comments s =
  let l = String.split_on_char '\n' s in
  List.filter_map (split_tsv_line ?comments) l

let yan_of_note = function
  | "1" -> Lib.Artefact.No
  | "2" -> Lib.Artefact.Alt
  | "3" -> Lib.Artefact.Yes
  | _ -> assert false

let bonus_of_note s =
  let f = float_of_string s in
  int_of_float (f *. 1.0)

(* Ranking helpers *)
(* ************************************************************************* *)

let dancer_ranking_res ~st r =
  Lib.Ranking.Res.map r
    ~judges:(fun dancer_id ->
        Lib.Target.(Any (Single { role = Leader; target = Db.Dancer.get ~st dancer_id; })))
    ~targets:(fun heat_target_id ->
        Db.Heat.get_one ~st heat_target_id
        |> Lib.Target.map_any ~f:(fun id -> Db.Dancer.get ~st id))


(* Import dancers *)
(* ************************************************************************* *)

let import_dancers ~st file =
  CCIO.with_in file (fun ch ->
      let g = CCIO.read_lines_gen ch in
      Gen.iter (fun s ->
          match split_tsv_line s with
          | None -> ()
          | Some [id; first_name; last_name; birthday; email] ->
            let id = int_of_string id in
            let birthday = if birthday = "" then None else Some (Db.Date.of_string birthday) in
            let email = if email = "" then None else Some email in
            Db.Dancer.Private.import () ~st ~id
              ~first_name ~last_name ?birthday ?email
              ~as_leader:None ~as_follower:None
          | _ ->
            assert false
        ) g
    )


(* Base class for importing an event *)
(* ************************************************************************* *)

class virtual importer (st : Db.State.t) = object(self)

  (* === Auto-correct === *)
  (* ==================== *)

  val max_dist_for_autocorrect = 2
  val mutable index = Db.Dancer.Index.mk ~st
  val mutable new_dancers = []

  method new_dancers = new_dancers

  method find_or_add_dancer ~first_name ~last_name ~event:(_ : Lib.Event.id) ?birthday ?email () =
    let first_name = String.trim first_name in
    let last_name = String.trim last_name in
    match Db.Dancer.Index.find ~limit:max_dist_for_autocorrect index ~first_name ~last_name with
    | Found d -> d
    | Not_found { suggestions; } ->
      let add () =
        let d =
          Db.Dancer.add ~st ()
            ?birthday ?email
            ~first_name ~last_name
            ~as_leader:None ~as_follower:None
        in
        index <- Db.Dancer.Index.add d index;
        new_dancers <- d :: new_dancers;
        d
      in
      begin match suggestions with
        | [] -> add ()
        | _ :: _ ->
          let l = List.map (fun d ->
              Db.Dancer.Index.distance d ~first_name ~last_name, d
            ) suggestions
          in
          begin match l with
            | [dist, dancer] when dist <= max_dist_for_autocorrect ->
              Logs.warn ~src (fun k->
                  k "Autocorrect: %s %s -> %s %s"
                    first_name last_name
                    (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer));
              dancer
            | _ ->
              let pp_dancer fmt (n, d) =
                Format.fprintf fmt "- (%d) %s %s" n (Lib.Dancer.first_name d) (Lib.Dancer.last_name d)
              in
              let pp_sep fmt () =
                Format.fprintf fmt "@ "
              in
              Logs.warn ~src (fun k->
                  k "@[<v 2>@[<h>Potentially already existing dancers for '%s %s':@]@ %a@]"
                    first_name last_name (Format.pp_print_list ~pp_sep pp_dancer) l);
              add ()
          end
      end

  (* === Dancers === *)
  (* =============== *)

  method import_bibs ~event:(_:Lib.Event.id) ~comp:(_:Lib.Competition.t) (_ : Otoml.t) = ()
  method import_dancers ~event:(_:Lib.Event.id) (_ : Otoml.t) = ()


  (* === Ranking === *)
  (* =============== *)

  method log_ranking r =
    let pp fmt r =
      let r = dancer_ranking_res ~st r in
      Lib.Ranking.Res.debug ~pp:(Lib.Target.print Lib.Dancer.print_compact) fmt r
    in
    match (r : _ Lib.Phase.any_ranking) with
    | Any Switchs { switchs; } ->
      Logs.debug ~src (fun k->k "Rankings:@\n%a" pp switchs)
    | Any Singles { leaders; follows; } ->
      Logs.debug ~src (fun k->
          k "Rankings:@\nLeaders:@\n%a@\n@\nFollowers:@\n%a"
            pp leaders pp follows)
    | Any Couples { couples; } ->
      Logs.debug ~src (fun k->k "Rankings:@\n%a" pp couples)
    | Any Trouples { trouples; } ->
      Logs.debug ~src (fun k->k "Rankings:@\n%a" pp trouples)

  method compute_ranking ~comp ~phase =
    Phase.Ranking.compute ~st ~comp ~phase


  (* === Phases === *)
  (* ============== *)

  (* Virtual methods: these will be instantiated based on the format version
       of the input file *)
  method virtual import_judges : phase:Lib.Phase.t -> Otoml.t -> unit
  method virtual import_heats : phase:Lib.Phase.t -> Otoml.t -> unit
  method virtual import_artefacts : event:Lib.Event.id -> phase:Lib.Phase.t -> Otoml.t -> unit

  method import_phase ~event ~comp ~round t =
    let judge_artefact_descr =
      Otoml.find t Db.Artefact.Descr.of_toml ["judge_artefacts_descr"]
    in
    let head_judge_artefact_descr =
      Otoml.find t Db.Artefact.Descr.of_toml ["head_artefacts_descr"]
    in
    let ranking_algorithm =
      Otoml.find t Db.Ranking.Algorithm.of_toml ["ranking_algorithm"]
    in
    let phase =
      Result.get_ok @@ Db.Phase.create ~st (Lib.Competition.id comp) round ~status:Finished
        ~ranking_algorithm ~judge_artefact_descr ~head_judge_artefact_descr
    in
    self#import_judges ~phase t;
    self#import_heats ~phase t;
    self#import_artefacts ~event ~phase t;
    ()

  method import_phase_opt ~event ~comp ~round t =
    match Otoml.find_opt t Otoml.get_value [Db.Round.toml_key round] with
    | None -> ()
    | Some t -> self#import_phase ~event ~comp ~round t

  method import_phases ~event ~comp t =
    self#import_phase_opt ~event ~comp ~round:Prelims t;
    self#import_phase_opt ~event ~comp ~round:Octofinals t;
    self#import_phase_opt ~event ~comp ~round:Quarterfinals t;
    self#import_phase_opt ~event ~comp ~round:Semifinals t;
    self#import_phase_opt ~event ~comp ~round:Finals t;
    ()

  (* === helper ==== *)
  (* =============== *)

  method check_div_access ~comp (r : Lib.Results.r) =
    match Lib.Competition.category comp with
    | Non_competitive _ -> ()
    | Competitive comp_div ->
      Lib.Results.explode r
      |> List.iter (fun (o : Lib.Results.o) ->
          let dancer = Db.Dancer.get ~st o.dancer in
          let divs =
          match (o.role : Lib.Role.t) with
            | Leader -> Lib.Dancer.as_leader dancer
            | Follower -> Lib.Dancer.as_follower dancer
            | Switch -> assert false (* TODO: fixme *)
          in
          let effective_divs =
            match divs with
            | None -> Lib.Divisions.Novice
            | _ -> divs
          in
          if not (Lib.Divisions.includes comp_div effective_divs) then begin
            Logs.err ~src (fun k->
              k "Dancer %a is not allowed to participate in a %a competition"
                Lib.Dancer.print dancer Lib.Division.print comp_div)
        end)

  (* === results === *)
  (* =============== *)

  method virtual parse_results_list :
    event:Lib.Event.id -> comp:Lib.Competition.t -> Otoml.t -> Lib.Results.r list

  method import_results ~event ~comp ?(check_divs=true) t =
    (* parse the results list *)
    let l = Otoml.find t (self#parse_results_list ~event ~comp) ["results"] in
    (* check whether we have imported artefacts for the finals, and if so
       check the results are coherent *)
    let finals_rankings =
      match Result.get_ok @@ Db.Competition.round ~st comp Finals with
      | None -> None
      | Some phase ->
        let ranking = Phase.Ranking.compute ~st ~comp ~phase in
        match ranking with
        (* TODO: accept trouples rankings (and maybe others ?) *)
        | Any Switchs _ | Any Singles _ | Any Trouples _
          -> failwith "non-couple ranking for a finals is not allowed"
        | Any Couples { couples; } ->
          Some (Lib.Ranking.Res.ranking @@ dancer_ranking_res ~st couples)
    in
    (* Record the results *)
    List.iter (fun (r : Lib.Results.r) ->
        (* Check whether the dancer had access to the division *)
        if check_divs then begin
          self#check_div_access ~comp r
        end;
        (* check the result is coherent with the ranking of finals *)
        begin match finals_rankings, r.result.finals with
          | Some finals_ranking, Ranked rank ->
                begin match Lib.Ranking.One.get finals_ranking rank, r.target with
                  | Some (rank', Lib.Target.Any Couple { leader; follower; }),
                    Any Couple { leader = { dancer = l; points= _ ;} ;
                                 follower = { dancer = f; points = _; }; }
                    when Lib.Rank.equal rank rank' &&
                        Lib.Id.equal l (Lib.Dancer.id leader) &&
                        Lib.Id.equal f (Lib.Dancer.id follower) -> ()
                  | Some (_, target), target' ->
                    Logs.err ~src (fun k ->
                        k "Finals ranking and competition results do not match for rank %a@\n%a@\n%a"
                          Lib.Rank.print rank
                          (Lib.Target.print Lib.Dancer.print) target
                          (Lib.Target.print (fun fmt r -> Lib.Id.print fmt r.Lib.Results.dancer)) target');
                    assert false
                  |  _ ->
                    Logs.err ~src (fun k ->
                        k "Finals ranking and competition results do not match for rank %a"
                      Lib.Rank.print rank)
                end
          | _ -> ()
        end;
        (* compute adequate promotions *)
        Db.Results.promotion ~st ~event:(Result.get_ok @@ Db.Event.get ~st event) ~comp r
        |> List.iter (Db.Promotion.record ~st);
        (* add the results **after** computing promotions *)
        Db.Results.add ~st r;
      ) l

  (* === competitions === *)
  (* ==================== *)

  method import_comp ~event t =
    let open Otoml in
    let name = Option.value ~default:"" @@ find_opt t get_string ["name"] in
    let kind = find t Db.Kind.of_toml ["kind"] in
    let category = find t Db.Category.of_toml ["category"] in
    let n_leaders = find t Otoml.get_integer ["leaders"] in
    let n_follows = find t Otoml.get_integer ["follows"] in
    let n_switchs =
      match find_opt t Otoml.get_integer ["switchs"] with
      | None -> 0
      | Some n -> n
    in
    let check_divs = find_opt t Otoml.get_boolean ["check_divs"] in
    let public = Option.value ~default:true (find_opt t get_boolean ["public"]) in
    let comp =
      match find_opt t get_integer ["id"] with
      | None ->
        Result.get_ok @@ Db.Competition.create ()
          ~st ~public ~status:Finished
          ~event_id:event ~name ~kind ~category
          ~n_leaders ~n_follows ~n_switchs ?check_divs
      | Some id ->
        Result.get_ok @@ Db.Competition.import ()
          ~st ~id ~public ~status:Finished
          ~event_id:event ~name ~kind ~category
          ~n_leaders ~n_follows ~n_switchs ?check_divs;
        Result.get_ok @@ Db.Competition.get ~st id
    in
    self#import_bibs ~event ~comp t;
    self#import_phases ~event ~comp t;
    self#import_results ~event ~comp ?check_divs t;
    ()

  method import_comps ~event t =
    let l = Otoml.get_table t in
    List.iter (fun (_name, t) -> self#import_comp ~event t) l

  (* === reform === *)
  (* ============== *)

  method import_reform t event =
    match Otoml.find_opt t Otoml.get_value ["reform"] with
    | None -> ()
    | Some t ->
      let reform_id = Otoml.find t Otoml.get_integer ["id"] in
      let reform : Lib.Reform.t =
        match reform_id with
        | 1 -> First
        | _ -> failwith (Format.asprintf "not a correct reform id: %d" reform_id)
      in
      Db.Reform.apply ~st ~event reform

  (* === event === *)
  (* ============= *)

  method import_event t =
    let open Otoml in
    let t = find t get_value ["event"] in
    let name = find t get_string ["name"] in
    let short_name = Option.value ~default:"" (find_opt t get_string ["short"]) in
    let start_date = find t Db.Date.of_toml ["start_date"] in
    let end_date = find t Db.Date.of_toml ["end_date"] in
    let public = Option.value ~default:true (find_opt t get_boolean ["public"]) in
    let event =
      match find_opt t get_integer ["id"] with
      | None ->
        Result.get_ok @@ Db.Event.create ~st ~name ~short_name ~start_date ~end_date ~public ~status:Finished
      | Some id ->
        Result.get_ok @@ Db.Event.import ~st ~id ~name ~short_name ~start_date ~end_date ~public ~status:Finished;
        id
    in
    begin match find_opt t get_value ["comps"] with
      | Some t ->
        self#import_dancers ~event t;
        self#import_comps ~event t
      | None -> ()
    end;
    self#import_reform t event;
    event

end


(* Format: FTW version 1 *)
(* ************************************************************************* *)

class ftw_1 st = object(self)

  (* === base class === *)
  (* ================== *)

  inherit importer st

  (* === bibs === *)
  (* ============ *)

  val mutable bibs = Lib.Id.Map.empty

  method clear_bibs =
    bibs <- Lib.Id.Map.empty

  method find_id ~bib =
    try
      let single_target = Lib.Id.Map.find bib bibs in
      match single_target with
      | Lib.Target.Single {target;_} -> target
    with Not_found -> failwith (Format.asprintf "did not find bib %d" bib)

  method! import_bibs ~event ~comp t =
    self#clear_bibs;
    match Otoml.find_opt t Otoml.get_string ["dancers"; "bibs"] with
    | None ->
      Logs.debug ~src (fun k->k "Not bibs found in file, skipping import")
    | Some tsv ->
      Logs.debug ~src (fun k->k "Bibs found, importing...");
      self#import_bibs_tsv tsv
        ~event ~competition:(Lib.Competition.id comp)
        ~first_name:0 ~last_name:1
        ~leader_bib:2 ~follow_bib:3

  method add_bib_opt ~competition bib_opt single_target =
    match bib_opt with
    | None -> ()
    | Some bib ->
      Db.Bib.add ~st ~competition ~target:(Lib.Target.Any single_target) ~bib;
      bibs <- Lib.Id.Map.add bib single_target bibs

  method import_bibs_tsv ~event ~competition ~first_name ~last_name ~leader_bib ~follow_bib tsv =
    List.iter (fun fields ->
        try
          let leader_bib = extract_bib (List.nth fields leader_bib) in
          let follow_bib = extract_bib (List.nth fields follow_bib) in
          if Option.is_some leader_bib ||
             Option.is_some follow_bib then
            let first_name = List.nth fields first_name in
            let last_name = List.nth fields last_name in
            let dancer =
              self#find_or_add_dancer ()
                ~first_name ~last_name ~event
            in
            self#add_bib_opt ~competition leader_bib (Lib.Target.Single {target=(Lib.Dancer.id dancer);role=Lib.Role.Leader});
            self#add_bib_opt ~competition follow_bib (Lib.Target.Single {target=(Lib.Dancer.id dancer);role=Lib.Role.Follower});
            ()
        with Failure msg ->
          let line = String.concat "\t" fields in
          Logs.err (fun k->k "Ignoring line in dancers tsv: '%s' (error: %s)(fields: %d)" line msg (List.length fields));
          ()
      ) (split_tsv tsv)


  (* === heats & artefacts === *)
  (* ========================= *)

  (* heats and judge panels are created based on the artefacts, so this does nothing *)
  method import_judges ~phase:_ _ = ()
  method import_heats ~phase:_ _ = ()

  method find_judge ~event s =
    assert (String.length s > 0);
    let find_id s =
      match String.split_on_char ',' s with
      | [first_name; last_name] ->
        Lib.Dancer.id (self#find_or_add_dancer ~event ~first_name ~last_name ())
      | _ ->
        Logs.err (fun k->k "Could not parse judge: '%s'" s);
        assert false
    in
    match s with
    | "Bonus" -> Bonus
    | _ when (String.length s > 0 && s.[0] = '*') ->
      let s = String.sub s 1 (String.length s - 1) in
      Head (find_id s)
    | _ ->
      Judge (find_id s)

  method parse_judges ~event = function
    | [] -> []
    | "" :: r -> self#parse_judges ~event r
    | s :: r -> self#find_judge ~event s :: self#parse_judges ~event r

  method parse_one_artefact ~descr scores =
    match (descr: Lib.Artefact.Descr.t) with
    | Ranking ->
      begin match scores with
        | s :: scores ->
          Lib.Artefact.Rank (Lib.Rank.mk (int_of_string s)), scores
        | _ ->
          Logs.err ~src (fun k->k "Missing artefacts");
          assert false
      end
    | Yans { criterions; } ->
      let n = List.length criterions in
      let l, scores = CCList.take_drop n scores in
      assert (List.length l = n);
      let l = List.map yan_of_note l in
      Lib.Artefact.Yans l, scores

  method parse_artefacts ~event ~judge_artefact_descr ~head_artefact_descr acc judges scores =
    match judges with
    (* order should not matter *)
    | [] -> acc, None
    | [Bonus] ->
      begin match scores with
        | [note] -> acc, Some (bonus_of_note note)
        | _ -> Logs.err ~src (fun k->k "Missing artefacts"); assert false
      end
    | Bonus :: _ :: _ ->
      Logs.err ~src (fun k->k "Bonus should be last"); assert false
    | Judge judge :: judges ->
      let artefact, scores = self#parse_one_artefact ~descr:judge_artefact_descr scores in
      self#parse_artefacts ~event
        ~judge_artefact_descr ~head_artefact_descr
        ((judge, artefact) :: acc) judges scores
    | Head judge :: judges ->
      let artefact, scores = self#parse_one_artefact ~descr:head_artefact_descr scores in
      self#parse_artefacts ~event
        ~judge_artefact_descr ~head_artefact_descr
        ((judge, artefact) :: acc) judges scores

  (* === Prelim artefacts === *)

  method parse_judges_and_artefacts : type a.
    event:Lib.Event.id ->
    judge_artefact_descr:Lib.Artefact.Descr.t ->
    head_artefact_descr:Lib.Artefact.Descr.t ->
    split:(string list -> (a * string list) option) ->
    skip_line:bool ->
    Otoml.t ->
    judge list * (a * ((Lib.Judge.id * Lib.Artefact.t) list * Lib.Bonus.t option)) list =
    fun ~event ~judge_artefact_descr ~head_artefact_descr ~split ~skip_line t ->
    let l = split_tsv ~comments:false (Otoml.get_string t) in
    (* Get the list of judges *)
    let judges, l =
      match l with
      | judges :: _ :: r when skip_line -> self#parse_judges ~event judges, r
      | judges :: r when not skip_line -> self#parse_judges ~event judges, r
      | _ ->
        Logs.err (fun k->k "Could not parse the list of judges (%d)" (List.length l));
        assert false
    in
    Logs.debug ~src (fun k ->k "%d lines" (List.length l));
    (* Parse artefacts *)
    let artefacts =
      List.filter_map (fun line ->
          match split line with
          | Some (id, scores) ->
            let artefacts = self#parse_artefacts [] judges scores
                ~event ~judge_artefact_descr ~head_artefact_descr
            in
            Some (id, artefacts)
          | None -> None
        ) l
    in
    judges, artefacts

  method import_singles_artefacts ~event ~phase t =
    let judge_artefact_descr = Lib.Phase.judge_artefact_descr phase in
    let head_artefact_descr = Lib.Phase.head_judge_artefact_descr phase in
    let phase = Lib.Phase.id phase in
    let split = function
      | _rank :: bib :: _name :: _total :: scores ->
        let id : Lib.Id.t = self#find_id ~bib:(Option.get @@ extract_bib bib) in
        Some (id, scores)
      | _ -> None
    in
    let leader_judges, leader_artefacts =
      Otoml.find t (
        self#parse_judges_and_artefacts
          ~event ~split ~skip_line:true
          ~judge_artefact_descr ~head_artefact_descr
      ) ["leaders_artefacts"]
    in
    let follow_judges, follow_artefacts =
      Otoml.find t (
        self#parse_judges_and_artefacts
          ~event ~split ~skip_line:true
          ~judge_artefact_descr ~head_artefact_descr
      ) ["followers_artefacts"]
    in
    (* Set judges *)
    let panel = make_singles_panel leader_judges follow_judges in
    Db.Judge.set ~st ~phase panel;
    (* add notes *)
    let add_heat_and_artefact ~role (dancer_id, (artefacts, bonus)) =
      let target = Db.Heat.add_single ~st ~phase ~heat:1 ~role dancer_id in
      List.iter (fun (judge, artefact) ->
          Db.Artefact.set ~st ~judge ~target artefact
        ) artefacts;
      match bonus with
      | None | Some 0 -> ()
      | Some b -> Db.Bonus.set ~st ~target b
    in
    List.iter (add_heat_and_artefact ~role:Leader) leader_artefacts;
    List.iter (add_heat_and_artefact ~role:Follower) follow_artefacts;
    ()

  method import_one_singles_artefacts ~event:_ ~phase:_ _t =
    assert false (* TODO *)

  (* === Couples artefacts === *)

  method import_couples_artefacts ~format ~event ~phase t =
    let judge_artefact_descr = Lib.Phase.judge_artefact_descr phase in
    let head_artefact_descr = Lib.Phase.head_judge_artefact_descr phase in
    let phase = Lib.Phase.id phase in
    let split =
      match format with
      | `Finals ->
        (function
          | leader :: follower :: ranks ->
            let leader_id = self#find_id ~bib:(extract_bib' leader) in
            let follow_id = self#find_id ~bib:(extract_bib' follower) in
            Some ((leader_id, follow_id), ranks)
          | _ -> None)
      | `Prelims ->
        (function
          | _rank :: leader :: _leader_name :: follower :: _follower_name :: _total :: scores ->
            let leader_id = self#find_id ~bib:(extract_bib' leader) in
            let follow_id = self#find_id ~bib:(extract_bib' follower) in
            Some ((leader_id, follow_id), scores)
          | _ -> None)
    in
    let judges, artefacts =
      Otoml.find t (
        self#parse_judges_and_artefacts
          ~event ~split ~skip_line:(match format with `Finals -> false | `Prelims -> true)
          ~judge_artefact_descr ~head_artefact_descr
      ) ["artefacts"]
    in
    let panel = make_couples_panel judges in
    Db.Judge.set ~st ~phase panel;
    (* add notes *)
    let add_heat_and_artefact ((leader, follower), (artefacts, bonus)) =
      let target = Db.Heat.add_couple ~st ~phase ~heat:1 ~leader ~follower in
      List.iter (fun (judge, artefact) ->
          Db.Artefact.set ~st ~judge ~target artefact
        ) artefacts;
      match bonus with
      | None -> ()
      | Some b -> Db.Bonus.set ~st ~target b
    in
    List.iter add_heat_and_artefact artefacts

  (* === Trouples artefacts === *)

  method import_trouples_artefacts ~format ~event:_ ~phase:_ _t =
    match format with
    | `Prelims | `Finals -> (* TODO *) assert false

  (* === Artefacts === *)

  method import_artefacts ~event ~phase t =
    let comp = Result.get_ok @@ Db.Competition.get ~st (Lib.Phase.competition phase) in
    match Lib.Competition.kind comp, Lib.Phase.round phase with
    (* J&J *)
    | Jack_and_Jill, (Prelims | Octofinals | Quarterfinals | Semifinals) ->
      self#import_singles_artefacts ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    | Jack_and_Jill, Finals ->
      self#import_couples_artefacts ~format:`Finals ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    (* J&J - Switch *)
    | Switch_JJ, (Prelims | Octofinals | Quarterfinals | Semifinals) ->
      self#import_one_singles_artefacts ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    | Switch_JJ, Finals ->
      self#import_couples_artefacts ~format:`Finals ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    (* High-lows and strictlys *)
    | (High_low _ | Routine | Strictly), (Prelims | Octofinals | Quarterfinals | Semifinals) ->
      self#import_couples_artefacts ~format:`Prelims ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    | (High_low _ | Routine | Strictly), Finals ->
      self#import_couples_artefacts ~format:`Finals ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    (* Triple Threats *)
    | Triple_threat, (Prelims | Octofinals | Quarterfinals | Semifinals) ->
      self#import_trouples_artefacts ~format:`Prelims ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)
    | Triple_threat, Finals ->
      self#import_trouples_artefacts ~format:`Finals ~event ~phase t;
      self#log_ranking (self#compute_ranking ~comp ~phase)


  (* === competition results === *)
  (* =========================== *)

  method parse_result res =
    let fail () = raise (Otoml.Type_error ("invalid result: " ^ res)) in
    if String.length res <= 0 then fail ()
    else
      let aux =
        let s = String.sub res 1 (String.length res - 1) in
        if s = "" then Lib.Results.Present
        else
          match int_of_string s with
          | i -> Lib.Results.Ranked (Lib.Rank.mk i)
          | exception Failure _ -> fail ()
      in
      match res.[0] with
      | 'F' -> Lib.Results.mk ~finals:aux ()
      | 'S' -> Lib.Results.mk ~semifinals:aux ()
      | 'Q' -> Lib.Results.mk ~quarterfinals:aux ()
      | 'O' -> Lib.Results.mk ~octofinals:aux ()
      | _ -> fail ()

  method parse_results_single_row ~event ~comp ~res ~role ~last_name ~first_name () =
    let dancer = self#find_or_add_dancer ~event ~first_name ~last_name () in
    let result = self#parse_result res in
    let p =
      Lib.Results.points ~event:(Result.get_ok @@ Db.Event.get ~st event) ~comp ~role result
    in
    let target =
      Lib.Target.(Any (Single { role;
        target = Lib.Results.{ dancer = (Lib.Dancer.id dancer); points = p; };
      }))
    in
    let r : Lib.Results.r = {
      competition = (Lib.Competition.id comp);
      result; target;
    }
    in
    r

  method parse_results_couple_row ~event ~comp ~res
    ~leader_last_name ~leader_first_name
    ~follow_last_name ~follow_first_name
    () =
    let leader =
      self#find_or_add_dancer ~event ~first_name:leader_first_name ~last_name:leader_last_name ()
    in
    let follower =
      self#find_or_add_dancer ~event ~first_name:follow_first_name ~last_name:follow_last_name ()
    in
    let result = self#parse_result res in
    let leader_points =
      Lib.Results.points ~event:(Result.get_ok @@ Db.Event.get ~st event) ~comp ~role:Leader result
    in
    let follow_points =
      Lib.Results.points ~event:(Result.get_ok @@ Db.Event.get ~st event) ~comp ~role:Follower result
    in
    let target =
      Lib.Target.(Any (Couple {
        leader = Lib.Results.{ dancer = (Lib.Dancer.id leader); points = leader_points; };
        follower = Lib.Results.{ dancer = (Lib.Dancer.id follower); points = follow_points; };
      }))
    in
    let r : Lib.Results.r = {
      competition = (Lib.Competition.id comp);
      result; target;
    }
    in
    r

  method parse_results_list ~event ~comp t =
    let contents = Otoml.get_string t in
    let lines = String.split_on_char '\n' contents in
    let rec aux acc = function
    | [] -> acc
    | line :: r when String.trim line = "" -> aux acc r
    | line :: r when String.length line <= 0 || line.[0] = '#' -> aux acc r
    | line1 :: line2 :: r ->
      begin match String.split_on_char '\t' (String.trim line1),
            String.split_on_char '\t' (String.trim line2) with
      | res :: "L" :: leader_last_name :: leader_first_name :: _,
        res' :: "F" :: follow_last_name :: follow_first_name :: _
        when String.equal res res' ->
        let res =
          self#parse_results_couple_row ~event ~comp ~res
                  ~leader_last_name ~leader_first_name
                  ~follow_last_name ~follow_first_name
                  ()
        in
        aux (res :: acc) r
      | res :: "L" :: last_name :: first_name :: _, _ ->
        let res =
          self#parse_results_single_row ~event ~comp ~res ~role:Leader ~first_name ~last_name ()
        in
        aux (res :: acc) (line2 :: r)
      | res :: "F" :: last_name :: first_name :: _, _ ->
        let res =
          self#parse_results_single_row ~event ~comp ~res ~role:Follower ~first_name ~last_name ()
        in
        aux (res :: acc) (line2 :: r)
      | _ ->
        Logs.err ~src (fun k->k "error in result !");
        raise (Otoml.Type_error (Format.asprintf  "not a valid result: '%s'" (line1 ^ "\n" ^ line2) ))
      end
      | _ -> assert false
      in
      aux [] lines

end

(* Format: FTW version 2 *)
(* ************************************************************************* *)

class ftw_2 st ~stable = object(_self)

  (* === base class === *)
  (* ================== *)

  inherit importer st

  (* === new dancers === *)
  (* =================== *)

  val mutable dancer_map = Lib.Id.Map.empty

  method! import_dancers ~event:(_: Lib.Event.id) t =
    if stable then
      (* stable format for long-term archive relies on an external list of
         dancers with stable ids, so the file should use dancer id and never bibs *)
      ()
    else begin
      match Otoml.find_opt t (Otoml.get_array Db.Dancer.of_toml) ["dancers"] with
      | None -> ()
      | Some l ->
        List.iter (fun d ->
            let stable_dancer =
              Db.Dancer.add ~st ()
                ?email:(Lib.Dancer.email d)
                ?birthday:(Lib.Dancer.birthday d)
                ~last_name:(Lib.Dancer.last_name d)
                ~first_name:(Lib.Dancer.first_name d)
                ~as_leader:None ~as_follower:None
            in
            dancer_map <- Lib.Id.Map.add (Lib.Dancer.id d) (Lib.Dancer.id stable_dancer) dancer_map
          ) l
    end

  method get_dancer id_in_file =
    if stable then id_in_file
    else begin
      match Lib.Id.Map.find_opt id_in_file dancer_map with
      | Some id -> id
      | None ->
        begin match Db.Dancer.get ~st id_in_file with
          | _ -> id_in_file
          | exception Not_found -> failwith (Format.asprintf "dancer id not in db: %d" id_in_file)
        end
    end

  (* === judge panel === *)
  (* =================== *)


  method import_judges ~phase t =
    let comp = Result.get_ok @@ Db.Competition.get ~st (Lib.Phase.competition phase) in
    let panel = Otoml.find_exn t Db.Judge.panel_of_toml ["judges"] in
    match Lib.Competition.kind comp, Lib.Phase.round phase, panel with
    | Jack_and_Jill, (Prelims | Octofinals | Quarterfinals | Semifinals), Singles _
    | Jack_and_Jill, Finals, Couples _
    | (Routine | Strictly | High_low _), _, Couples _ ->
      Db.Judge.set ~st ~phase:(Lib.Phase.id phase) panel
    | _ ->
      Logs.err ~src (fun k->k "Incoherent judge panel for phase")

  (* === heats & artefacts === *)
  (* ========================= *)

  val mutable heat_target_map = Lib.Id.Map.empty

  method import_heats ~phase t =
    let comp = Result.get_ok @@ Db.Competition.get ~st (Lib.Phase.competition phase) in
    match Lib.Competition.kind comp, Lib.Phase.round phase with
    | Jack_and_Jill, (Prelims | Octofinals | Quarterfinals | Semifinals) ->
      let heats = Otoml.find_exn t Db.Heat.regular_heats_of_toml ["heats"] in
      let aux ~heat ~role single =
        let new_id =
          Db.Heat.add_single
            ~st ~phase:(Lib.Phase.id phase)
            ~heat ~role (Lib.Target.Single.dancer (Lib.Target.With_id.target single))
        in
        heat_target_map <- Lib.Id.Map.add (Lib.Target.With_id.id single) new_id heat_target_map
      in
      let aux heat (one: Lib.Heat.regular) =
        List.iter (aux ~heat ~role:Leader) one.leaders;
        List.iter (aux ~heat ~role:Follower) one.followers
      in
      aux 0 heats.unallocated;
      Array.iteri aux heats.heats
    | Jack_and_Jill, Finals
    | (Routine | Strictly | High_low _), _ ->
      let heats = Otoml.find_exn t Db.Heat.regular_heats_of_toml ["heats"] in
      let aux heat (couples_heat : Lib.Heat.regular) =
        List.iter (fun couple ->
            let new_id =
              Db.Heat.add_couple
                ~st ~phase:(Lib.Phase.id phase) ~heat
                ~leader:(Lib.Target.Couple.leader (Lib.Target.With_id.target couple))
                ~follower:(Lib.Target.Couple.follower (Lib.Target.With_id.target couple))
            in
            heat_target_map <- Lib.Id.Map.add (Lib.Target.With_id.id couple) new_id heat_target_map
          ) couples_heat.couples
      in
      aux 0 heats.unallocated;
      Array.iteri aux heats.heats
    | _ -> (* TODO *) assert false

  method import_artefacts ~event:_ ~phase t =
    let aux descr field =
      let parse = Otoml.get_array (Db.Artefact.Targeted.of_toml ~descr) in
      let l = Otoml.find_exn t parse [field] in
      List.iter (fun ({ judge; target; artefact; } : Db.Artefact.Targeted.t) ->
          let new_id = Lib.Id.Map.find target heat_target_map in
          Db.Artefact.set ~st ~judge ~target:new_id artefact
        ) l
    in
    aux (Lib.Phase.head_judge_artefact_descr phase) "head_artefacts";
    aux (Lib.Phase.judge_artefact_descr phase) "judge_artefacts";
    ()


  (* === competition results === *)
  (* =========================== *)

  method parse_results_list ~event:_ ~comp t =
    Otoml.get_array (fun t ->
        let target = Otoml.find t (Db.Target.of_toml ~of_toml:Db.Results.p_of_toml) ["target"] in
        let result = Otoml.find t Db.Results.of_toml ["result"] in
        let r : Lib.Results.r = {
          competition = (Lib.Competition.id comp);
          result; target;
        } in
        r
      ) t

end

(* Import from a single file *)
(* ************************************************************************* *)

let from_file ~st acc path =
  let+ prev_contents = acc in
  let start_time = Unix.gettimeofday () in
  Logs.debug ~src (fun k->k "%s : reading input file..." (Filename.basename path));
  let+ t = Otoml.Parser.from_file_result path in
  try
    let importer : importer =
      match Otoml.find t Otoml.get_string ["config"; "format"] with
      | "ftw.1" -> (new ftw_1 st :> importer)
      | "ftw.2" -> (new ftw_2 st ~stable:false :> importer)
      | "ftw.2-stable" -> (new ftw_2 st ~stable:true :> importer)
      | _ -> assert false
    in
    let ev = importer#import_event t in
    let new_dancers = importer#new_dancers in
    let stop_time = Unix.gettimeofday () in
    Logs.info ~src (fun k->k "%s : finished import in %.4fs"
                       (Filename.basename path) (stop_time -. start_time));
    Ok ((ev, new_dancers) :: prev_contents)
  with exn ->
    let bt = Printexc.get_backtrace () in
    Logs.err ~src (fun k->
        k "Import failed due to exception: %s@\n@[<h>%a@]"
          (Printexc.to_string exn) Format.pp_print_text bt
      );
    Error "Exception while importing"


(* File/Directory interaction *)
(* ************************************************************************* *)

let list_files path =
  let all_files = Gen.to_list @@ CCIO.File.read_dir ~recurse:true (CCIO.File.make path) in
  let files = List.filter (fun file_path -> Filename.extension file_path = ".toml") all_files in
  List.sort (fun f1 f2 ->
      String.compare (Filename.basename f1) (Filename.basename f2)
    ) files

let import_event ~st path =
  List.fold_left (from_file ~st) (Ok []) (list_files path)

