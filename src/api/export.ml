
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

let src = Logs.Src.create "ftw.export"

type dancer_export =
  | Internal
  | External of { dancer_file : string; }

(* Dancers & bibs *)
(* ************************************************************************* *)

let append_dancers file l =
  let ch = open_out_gen [Open_append; Open_creat; Open_text] 0o644 file in
  let fmt = Format.formatter_of_out_channel ch in
  let l = List.sort (fun d d' -> Lib.Id.compare (Lib.Dancer.id d) (Lib.Dancer.id d')) l in
  List.iter (fun d ->
      Format.fprintf fmt "%d	%s	%s	%s	%s@\n"
        (Lib.Dancer.id d)
        (Lib.Dancer.first_name d) (Lib.Dancer.last_name d)
        (match Lib.Dancer.birthday d with None -> "" | Some date -> Db.Date.to_string date)
        (match Lib.Dancer.email d with None -> "" | Some email -> email)
    ) l


(* Results *)
(* ************************************************************************* *)

let export_results ~st comp =
  let results = Db.Results.find ~st (`Competition comp) in
  [ "results", Otoml.array (List.map (fun (res : Lib.Results.r) ->
        Otoml.inline_table [
          "target", Db.Target.to_toml ~to_toml:Db.Results.p_to_toml res.target;
          "result", Db.Results.to_toml res.result;
        ]) results)
  ]

(* Phases *)
(* ************************************************************************* *)

let all_singles_artefacts ~st ~phase
    ~judge_artefacts ~head_artefacts (heats : Lib.Heat.regular Lib.Heat.heats) =
  let aux ~judging ~descr judge =
    let aux single =
      let target = Lib.Target.With_id.id single in
      let artefact = Db.Artefact.get ~descr ~st ~judge ~target in
      Db.Artefact.Targeted.to_toml { judge; target; artefact; }
    in
    List.concat_map (fun (heat : Lib.Heat.regular) ->
        match (judging : Lib.Judging.t) with
        | Head { targets = `Singles } ->
          List.map aux heat.leaders @
          List.map aux heat.followers
        | Leaders ->
          List.map aux heat.leaders
        | Followers ->
          List.map aux heat.followers
        | _ ->
          assert false
      ) (heats.unallocated :: Array.to_list heats.heats)
  in
  match Db.Judge.get ~st ~phase with
  | Singles { leaders; followers; head; } ->
    Otoml.array (
      List.concat_map (aux ~judging:Leaders ~descr:judge_artefacts) leaders @
      List.concat_map (aux ~judging:Followers ~descr:judge_artefacts) followers
    ),
    Otoml.array (
      Option.fold ~none:[] ~some:(aux ~judging:(Head { targets = `Singles}) ~descr:head_artefacts) head
    )
  | _ -> assert false

let all_couples_artefacts ~st ~phase
    ~judge_artefacts ~head_artefacts (heats : Lib.Heat.regular Lib.Heat.heats) =
  let aux ~judging ~descr judge =
    let aux couple =
      let target = Lib.Target.With_id.id couple in
      let artefact = Db.Artefact.get ~descr ~st ~judge ~target in
      Db.Artefact.Targeted.to_toml { judge; target; artefact; }
    in
    List.concat_map (fun (heat : Lib.Heat.regular) ->
        match (judging : Lib.Judging.t) with
        | Head { targets = `Couples } | Couples ->
          List.map aux heat.couples
        | _ ->
          assert false
      ) (heats.unallocated :: Array.to_list heats.heats)
  in
  match Db.Judge.get ~st ~phase with
  | Couples { couples; head; } ->
    Otoml.array (
      List.concat_map (aux ~judging:Couples ~descr:judge_artefacts) couples
    ),
    Otoml.array (
      Option.fold ~none:[] ~some:(aux ~judging:(Head { targets = `Couples }) ~descr:head_artefacts) head
    )
  | _ ->
    assert false

let export_phase ~st ~comp phase =
  let judge_artefacts = Lib.Phase.judge_artefact_descr phase in
  let head_artefacts = Lib.Phase.head_judge_artefact_descr phase in
  let ranking_algorithm = Lib.Phase.ranking_algorithm phase in
  let judge_panel = Db.Judge.get ~st ~phase:(Lib.Phase.id phase) in
  let heats_toml, judge_artefacts_toml, head_artefacts_toml =
    match judge_panel with
    | Couples _ ->
      let heats =
        match Db.Heat.get ~st ~comp ~phase with
        | Regular heats -> heats | _ -> assert false
      in
      let heats_toml = Db.Heat.regular_heats_to_toml heats in
      let judge_artefacts_toml, head_artefacts_toml =
        all_couples_artefacts ~st ~phase:(Lib.Phase.id phase) ~judge_artefacts ~head_artefacts heats
      in
      heats_toml, judge_artefacts_toml, head_artefacts_toml
    | Singles _ ->
      let heats =
        match Db.Heat.get ~st ~comp ~phase with
        | Regular heats -> heats | _ -> assert false
      in
      let heats_toml = Db.Heat.regular_heats_to_toml heats in
      let judge_artefacts_toml, head_artefacts_toml =
        all_singles_artefacts ~st ~phase:(Lib.Phase.id phase) ~judge_artefacts ~head_artefacts heats
      in
      heats_toml, judge_artefacts_toml, head_artefacts_toml
    | _ -> assert false (* TODO: fixme *)
  in
  let t = Otoml.table [
      "judge_artefacts_descr", Db.Artefact.Descr.to_toml judge_artefacts;
      "head_artefacts_descr", Db.Artefact.Descr.to_toml head_artefacts;
      "ranking_algorithm", Db.Ranking.Algorithm.to_toml ranking_algorithm;
      "judges", Db.Judge.panel_to_toml judge_panel;
      "heats", heats_toml;
      "head_artefacts", head_artefacts_toml;
      "judge_artefacts", judge_artefacts_toml;
    ]
  in
  let toml_key = Db.Round.toml_key (Lib.Phase.round phase) in
  toml_key, t

let export_phases ~st ~comp phases =
  Logs.debug ~src (fun k->k "Starting phases export...");
  let l = List.map (export_phase ~st ~comp) phases in
  l

(* Competitions *)
(* ************************************************************************* *)

let comp_name comp =
  match Lib.Competition.name comp with
  | "" ->
    begin match Lib.Competition.kind comp, Lib.Competition.category comp with
      | Jack_and_Jill, Competitive Novice -> "jj_novice"
      | Jack_and_Jill, Competitive Intermediate -> "jj_inter"
      | Jack_and_Jill, Competitive Advanced -> "jj_advanced"
      | Routine, Non_competitive Regular -> "cc"
      | _ -> Format.asprintf "comp%d" (Lib.Competition.id comp)
    end
  | s -> s

let export_comp ~st comp =
  Logs.debug ~src (fun k->k "Exporting competition %d" (Lib.Competition.id comp));
  let results_fields = export_results ~st comp in
  let phases = Result.get_ok @@ Db.Competition.phases ~st comp in
  let phases_fields = export_phases ~st ~comp phases in
  let t = Otoml.table (
      ("id", Otoml.integer (Lib.Competition.id comp)) ::
      ("name", Otoml.string (Lib.Competition.name comp)) ::
      ("kind", Db.Kind.to_toml (Lib.Competition.kind comp)) ::
      ("category", Db.Category.to_toml (Lib.Competition.category comp)) ::
      ("leaders", Otoml.integer (Lib.Competition.n_leaders comp)) ::
      ("follows", Otoml.integer (Lib.Competition.n_follows comp)) ::
      ("check_divs", Otoml.boolean (Lib.Competition.check_divs comp)) ::
      results_fields @
      phases_fields
    )
  in
  comp_name comp, t

let export_comps ~st comps =
  Logs.debug ~src (fun k->k "Starting competitions export...");
  let l = List.map (export_comp ~st) comps in
  ["comps", Otoml.table l]


(* Events *)
(* ************************************************************************* *)

let event_toml ~st ~local event_id =
  Logs.debug ~src (fun k->k "Exporting event %d" event_id);
  let format = if not local then "ftw.2" else assert false (* TODO: add local event export *) in
  let event = Result.get_ok @@ Db.Event.get ~st event_id in
  let comps = Result.get_ok @@ Db.Competition.from_event ~st (Lib.Event.id event) in
  let comp_fields = export_comps ~st comps in
  let id = Otoml.integer (Lib.Event.id event) in
  let name = Otoml.string (Lib.Event.name event) in
  let short_name = Otoml.string (Lib.Event.short_name event) in
  let start_date = Db.Date.to_toml (Lib.Event.start_date event) in
  let end_date = Db.Date.to_toml (Lib.Event.end_date event) in
  Otoml.table [
    "config", Otoml.table [
      "format", Otoml.string format;
    ];
    "event", Otoml.table (
      ("id", id) ::
      ("name", name) ::
      ("short", short_name) ::
      ("start_date", start_date) ::
      ("end_date", end_date) ::
      comp_fields
    );
  ]

let export_event ~st path event_id =
  try
    let toml = event_toml ~st ~local:false event_id in
    Logs.debug ~src (fun k->k "Finished collating data, writing to file %s" path);
    let ch = open_out path in
    Otoml.Printer.to_channel ch toml
      ~indent_width:2
      ~indent_character:' '
      ~indent_subtables:false
      ~newline_before_table:true
      ~force_table_arrays:false
    ;
    close_out ch;
    Ok ()
  with exn ->
    let bt = Printexc.get_backtrace () in
    Logs.err ~src (fun k->
        k "Export failed due to exception:%s@\n@[<h>%a@]"
          (Printexc.to_string exn) Format.pp_print_text bt
      );
    Error ()

