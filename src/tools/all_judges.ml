
module Db = Ftw_db
module Lib = Ftw_lib
module Api = Ftw_api
open! Api.Syntax

let exec ~st () =
  let* ev_id_list = Db.Event.list ~st in
  let ev_id_list = List.sort Lib.Id.compare ev_id_list in
  let map ~f l =
    List.map (fun (ev, comps) ->
        List.map (fun (comp, phases) ->
            List.map (fun (phase, panel) ->
                f ev comp phase panel
              ) phases
          ) comps
      ) l
  in
  let events = List.map (fun ev_id ->
      let ev = Result.get_ok @@ Db.Event.get ~st ev_id in
      let comps =
        List.map (fun comp ->
            let phases =
              List.map (fun phase ->
                  let panel = Db.Judge.get ~st ~phase:(Lib.Phase.id phase) in
                  phase, panel
                ) (Result.get_ok @@ Db.Competition.phases ~st comp)
            in
            comp, phases
          )
          (Result.get_ok @@ Db.Competition.from_event ~st ev_id)
      in
      ev, comps
    ) ev_id_list
  in
  let judges =
    List.filter_map (fun dancer ->
        let b = ref false in
        let dancer_id = Lib.Dancer.id dancer in
        let t id = Lib.Id.equal id dancer_id in
        let o = function None -> false | Some id -> t id in
        let t' l = List.exists t l in
        let r pos = b := true; pos in
        let l =
          map events ~f:(fun _ev _comp _phase panel ->
              match (panel : Lib.Id.t Lib.Judge.panel) with
              | Trouples { trouples; head; } ->
                if o head then r "H"
                else if t' trouples then r "T"
                else ""
              | Couples { couples; head; } ->
                if o head then r "H"
                else if t' couples then r "C"
                else ""
              | Singles { leaders; followers; head; } ->
                if o head then r "H"
                else if t' leaders then r "L"
                else if t' followers then r "F"
                else ""
              | Switch { dancers; head; } ->
                if o head then r "H"
                else if t' dancers then r "S"
                else ""
            )
        in
        if !b then Some (dancer, l) else None
      ) (Db.Dancer.list ~st)
  in
  (* print events *)
  ignore @@ map events ~f:(fun ev _comp _phase _panel ->
      Format.printf "\t%s %04d"
        (Lib.Event.short_name ev)
        (Lib.Date.year (Lib.Event.start_date ev))
    );
  Format.printf "@.";
  (* print comps *)
  ignore @@ map events ~f:(fun _ev comp _phase _panel ->
      Format.printf "\t%s"
        (match Lib.Competition.name comp with
         | "" -> 
           begin match Lib.Competition.kind comp, Lib.Competition.category comp with
             | Jack_and_Jill, Competitive Novice -> "JJ Initié"
             | Jack_and_Jill, Competitive Intermediate -> "JJ Inter"
             | Jack_and_Jill, Competitive Advanced -> "JJ Adv"
             | Routine, Non_competitive Regular -> "Routine"
             | _ -> Format.asprintf "comp-%d" (Lib.Competition.id comp)
           end
         | name -> name)
    );
  Format.printf "@.";
  (* print phases *)
  ignore @@ map events ~f:(fun _ev _comp phase _panel ->
      Format.printf "\t%a" Lib.Round.print (Lib.Phase.round phase)
    );
  Format.printf "@.";
  (* print judges *)
  List.iter (fun (dancer, l) ->
      Format.printf "%s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer);
      List.iter (List.iter (List.iter (fun pos -> Format.printf "\t%s" pos))) l;
      Format.printf "@.";
      ()
    ) judges;
  ok ()


let () =
  Sys.catch_break true;
  Printexc.record_backtrace true;
  Fmt_tty.setup_std_outputs ();
  Logs.set_level ~all:true (Some Debug);
  let main_path = ref "" in
  let user_path = ref "" in
  let anon_fun _ = () in
  let usage_msg = "todo..." in
  let args = [
    "--db", Arg.Set_string main_path, "main db path";
    "--users", Arg.Set_string user_path, "user db path";
  ] in
  Arg.parse args anon_fun usage_msg;
  let st = Db.State.mk ~init:true ~user_path:!user_path ~main_path:!main_path in
  ignore @@ exec ~st ()


