(* Disable the unused warning *)
[@@@warning "-32"]

module Db = Ftw_db
module Lib = Ftw_lib

type person = {
  dancer : Lib.Dancer.id;
  user : Db.User.t;
}

let dancer t = t.dancer
let user t = t.user

let mk ~st ~dancer ~username ~pwd =
  let user = Db.User.create ~st ~email:"" ~username ~pwd ~dancer_id:dancer in
  { dancer; user; }

let criterions : Lib.Artefact.Descr.yan_criterions =
  { criterions = ["tk"; "mu"; "tw"] }

let ranking_algorithm : Lib.Ranking.Algorithm.t =
  let w : Lib.Ranking.Yan_weighted.weight = { yes = 3; alt = 2; no = 1; } in
  let w' : Lib.Ranking.Yan_weighted.weight = { yes = 3; alt = 2; no = 1; } in
  Yan_weighted {
    weights = [ w'; w; w];
    head_weights = [ w ];
  }

let create_jj ~st ~ev ~div ~head ~judges_leaders ~judges_follows () =
  let comp =
    Result.get_ok @@ Db.Competition.create ()
      ~st ~event_id:ev ~name:""
      ~public:false ~status:Registration
      ~n_leaders:0 ~n_follows:0 ~n_switchs:0
      ~kind:Jack_and_Jill ~category:(Competitive div)
  in
  let () = Db.Position.add ~st ~user:(user head) (Head_Judge {ev;comp = Lib.Competition.id comp}) in
  let prelims =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Prelims
      ~ranking_algorithm
      ~judge_artefact_descr:(Yans criterions)
      ~head_judge_artefact_descr:(Yans { criterions = ["*"]})
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id prelims; })) judges_leaders in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id prelims; })) judges_follows in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id prelims) (Singles {
      head = Some (dancer head);
      leaders = List.map dancer judges_leaders;
      followers = List.map dancer judges_follows;
    })
  in
  let semis =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Semifinals
      ~ranking_algorithm
      ~judge_artefact_descr:(Yans criterions)
      ~head_judge_artefact_descr:(Yans { criterions = ["*"]})
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id semis; })) judges_leaders in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id semis; })) judges_follows in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id semis) (Singles {
      head = Some (dancer head);
      leaders = List.map dancer judges_leaders;
      followers = List.map dancer judges_follows;
    })
  in
  let finals =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Finals
      ~ranking_algorithm:(RPSS ())
      ~judge_artefact_descr:Ranking
      ~head_judge_artefact_descr:Ranking
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id finals; })) judges_leaders in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id finals; })) judges_follows in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id finals) (Couples {
      head = Some (dancer head);
      couples = List.map dancer (judges_leaders @ judges_follows);
    })
  in
  ()

let create_strictly ~st ~ev ~name ~head ~judges ?bibs () =
  let comp =
    Result.get_ok @@ Db.Competition.create ()
      ~st ~event_id:ev ~name
      ~public:false ~status:Distribution
      ~n_leaders:0 ~n_follows:0 ~n_switchs:0
      ~kind:Strictly ~category:(Non_competitive Regular)
  in
  let () = Db.Position.add ~st ~user:(user head) (Head_Judge {ev;comp = Lib.Competition.id comp}) in
  let prelims =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Prelims
      ~ranking_algorithm
      ~judge_artefact_descr:(Yans criterions)
      ~head_judge_artefact_descr:(Yans { criterions = ["*"]})
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id prelims; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id prelims) (Couples {
      head = Some (dancer head);
      couples = List.map dancer judges;
    })
  in
  let finals =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Finals
      ~ranking_algorithm:(RPSS ())
      ~judge_artefact_descr:Ranking
      ~head_judge_artefact_descr:Ranking
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id finals; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id finals) (Couples {
      head = Some (dancer head);
      couples = List.map dancer judges;
    })
  in
  begin match bibs with
    | None -> ()
    | Some (file, find_dancer) ->
      let ch = open_in file in
      CCIO.read_lines_iter ch (fun line ->
          if String.length line > 0 && line.[0] = '#' then ()
          else match String.split_on_char '\t' line with
            | bib :: leader_first_name :: leader_last_name :: follow_first_name :: follow_last_name :: _ ->
              let bib = int_of_string bib in
              let leader = find_dancer ~first_name:leader_first_name ~last_name:leader_last_name in
              let follower = find_dancer ~first_name:follow_first_name ~last_name:follow_last_name in
              Db.Bib.add ~st ~competition:(Lib.Competition.id comp) ~bib ~target:(Any (Couple { leader; follower; }))
            | _ -> assert false
        )
  end;
  comp

let create_switch_jj ~st ~ev ~name ~head ~judges ?bibs () =
  let comp =
    Result.get_ok @@ Db.Competition.create ()
      ~st ~event_id:ev ~name
      ~public:false ~status:Distribution
      ~n_leaders:0 ~n_follows:0 ~n_switchs:0
      ~kind:Switch_JJ ~category:(Non_competitive Regular)
  in
  let () = Db.Position.add ~st ~user:(user head) (Head_Judge {ev;comp = Lib.Competition.id comp}) in
  let prelims =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Prelims
      ~ranking_algorithm
      ~judge_artefact_descr:(Yans criterions)
      ~head_judge_artefact_descr:(Yans { criterions = ["*"]})
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id prelims; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id prelims) (Switch {
      head = Some (dancer head);
      dancers = List.map dancer judges;
    })
  in
  let finals =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Finals
      ~ranking_algorithm:(RPSS ())
      ~judge_artefact_descr:Ranking
      ~head_judge_artefact_descr:Ranking
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id finals; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id finals) (Couples {
      head = Some (dancer head);
      couples = List.map dancer judges;
    })
  in
  begin match bibs with
    | None -> ()
    | Some (file, find_dancer) ->
      let ch = open_in file in
      CCIO.read_lines_iter ch (fun line ->
          if String.length line > 0 && line.[0] = '#' then ()
          else match String.split_on_char '\t' line with
            | bib :: first_name :: last_name :: _ ->
              let bib = int_of_string bib in
              let dancer = find_dancer ~first_name ~last_name in
              Db.Bib.add ~st ~competition:(Lib.Competition.id comp) ~bib ~target:(Any (Single { target = dancer; role = Switch; }))
            | _ -> assert false
        )
  end;
  comp

let create_triple ~st ~ev ~name ~head ~judges ?bibs () =
  let comp =
    Result.get_ok @@ Db.Competition.create ()
      ~st ~event_id:ev ~name
      ~public:false ~status:Distribution
      ~n_leaders:0 ~n_follows:0 ~n_switchs:0
      ~kind:Triple_threat ~category:(Non_competitive Regular)
  in
  let () = Db.Position.add ~st ~user:(user head) (Head_Judge {ev;comp = Lib.Competition.id comp}) in
  let prelims =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Prelims
      ~ranking_algorithm
      ~judge_artefact_descr:(Yans criterions)
      ~head_judge_artefact_descr:(Yans { criterions = ["*"]})
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id prelims; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id prelims) (Trouples {
      head = Some (dancer head);
      trouples = List.map dancer judges;
    })
  in
  let finals =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Finals
      ~ranking_algorithm:(RPSS ())
      ~judge_artefact_descr:Ranking
      ~head_judge_artefact_descr:Ranking
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id finals; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id finals) (Trouples {
      head = Some (dancer head);
      trouples = List.map dancer judges;
    })
  in
  begin match bibs with
    | None -> ()
    | Some (file, find_dancer) ->
      let ch = open_in file in
      CCIO.read_lines_iter ch (fun line ->
          if String.length line > 0 && line.[0] = '#' then ()
          else match String.split_on_char '\t' line with
            | bib :: dancer1_first_name :: dancer1_last_name ::
                     dancer2_first_name :: dancer2_last_name ::
                     dancer3_first_name :: dancer3_last_name :: _ ->
              let bib = int_of_string bib in
              let dancer1 = find_dancer ~first_name:dancer1_first_name ~last_name:dancer1_last_name in
              let dancer2 = find_dancer ~first_name:dancer2_first_name ~last_name:dancer2_last_name in
              let dancer3 = find_dancer ~first_name:dancer3_first_name ~last_name:dancer3_last_name in
              Db.Bib.add ~st ~competition:(Lib.Competition.id comp) ~bib
                ~target:(Any (Trouple { target1= dancer1; target2 = dancer2; target3 = dancer3; }))
            | _ -> assert false
        )
  end;
  comp


let create_all_in ~st ~ev ~head ~judges ~high () =
  let comp =
    Result.get_ok @@ Db.Competition.create ()
      ~st ~event_id:ev
      ~name:(Format.asprintf "All-In(%a)" Lib.Role.print high)
      ~public:false ~status:Setup
      ~n_leaders:0 ~n_follows:0 ~n_switchs:0
      ~kind:(High_low { high }) ~category:(Non_competitive Regular)
  in
  let () = Db.Position.add ~st ~user:(user head) (Head_Judge {ev;comp = Lib.Competition.id comp}) in
  let prelims =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Prelims
      ~ranking_algorithm
      ~judge_artefact_descr:(Yans criterions)
      ~head_judge_artefact_descr:(Yans { criterions = ["*"]})
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id prelims; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id prelims) (Couples {
      head = Some (dancer head);
      couples = List.map dancer judges;
    })
  in
  let finals =
    Result.get_ok @@ Db.Phase.create ~st ~status:Inactive
      (Lib.Competition.id comp) Finals
      ~ranking_algorithm:(RPSS ())
      ~judge_artefact_descr:Ranking
      ~head_judge_artefact_descr:Ranking
  in
  let () = List.iter (fun t -> Db.Position.add ~st ~user:(user t) (Judge {ev; comp = Lib.Competition.id comp; phase = Lib.Phase.id finals; })) judges in
  let () =
    Db.Judge.set ~st ~phase:(Lib.Phase.id finals) (Couples {
      head = Some (dancer head);
      couples = List.map dancer judges;
    })
  in
  ()

let exec ~st () =
  (* People *)
  let admin = Db.User.create ~st ~email:"" ~username:"admin" ~pwd:"passwd" ~dancer_id:19 in
  let () = Db.Position.add ~st ~user:admin Admin in

  let clerk = Db.User.create ~st ~email:"" ~username:"clerk" ~pwd:"funky" ~dancer_id:119 in

  let _lea = mk ~st ~dancer:2 ~username:"lea" ~pwd:"" in
  let _bivas = mk ~st ~dancer:47 ~username:"bivas" ~pwd:"" in
  let _riri = mk ~st ~dancer:158 ~username:"riri" ~pwd:"" in
  let _mathilde = mk ~st ~dancer:50 ~username:"mathilde" ~pwd:"" in
  let _marianne = mk ~st ~dancer:160 ~username:"marianne" ~pwd:"" in
  let _gaelle = mk ~st ~dancer:117 ~username:"gaelle" ~pwd:"" in
  let _popi = mk ~st ~dancer:58 ~username:"popi" ~pwd:"" in
  let _alexis = mk ~st ~dancer:98 ~username:"alexis" ~pwd:"" in
  let _pm = mk ~st ~dancer:66 ~username:"pm" ~pwd:"" in
  let _antoine = mk ~st ~dancer:214 ~username:"antoine" ~pwd:"" in
  let _alix = mk ~st ~dancer:332 ~username:"alix" ~pwd:"" in
  let _corbet = mk ~st ~dancer:144 ~username:"corbet" ~pwd:"" in
  let _lisa = mk ~st ~dancer:348 ~username:"lisa" ~pwd:"" in
  let _filam = mk ~st ~dancer:59 ~username:"filam" ~pwd:"" in
  let _pbk = mk ~st ~dancer:49 ~username:"pbk" ~pwd:"" in
  let _dom = mk ~st ~dancer:166 ~username:"dom" ~pwd:"" in
  let _emilie = mk ~st ~dancer:196 ~username:"emilie" ~pwd:"" in
  let _augustin = mk ~st ~dancer:434 ~username:"augustin" ~pwd:"" in
  let _berton = mk ~st ~dancer:70 ~username:"berton" ~pwd:"" in
  let _romain = mk ~st ~dancer:92 ~username:"romain" ~pwd:"" in
  let _theo = mk ~st ~dancer:42 ~username:"theo" ~pwd:"" in
  let _camille = mk ~st ~dancer:123 ~username:"camille" ~pwd:"" in

  (* Event & Comps *)
  let ev =
    Result.get_ok @@
    Db.Event.create ~st ~name:"Funky Cup" ~short_name:"funky"
      ~start_date:(Lib.Date.mk ~day:5 ~month:12 ~year:2026)
      ~end_date:(Lib.Date.mk ~day:5 ~month:12 ~year:2026)
      ~public:false ~status:In_progress
  in

  let () = Db.Position.add ~st ~user:clerk (Clerk {ev}) in


  let index = lazy (Db.Dancer.Index.mk ~st) in
  let _find_dancer ~first_name ~last_name =
    match Db.Dancer.Index.find ~limit:0 (Lazy.force index) ~first_name ~last_name with
    | Found dancer -> Lib.Dancer.id dancer
    | Not_found _ -> Lib.Dancer.id @@ Db.Dancer.add ~st ~first_name ~last_name ~as_leader:None ~as_follower:None ()
  in

  (* SCR4T J&J *)
  (*
  let _jj_novice =
    create_jj ()
      ~st ~ev ~div:Novice ~head:_bivas
      ~judges_leaders:[_gaelle;_popi;_alexis;_antoine]
      ~judges_follows:[_lea;_mathilde;_marianne;_pm]
  in
  let _jj_inter =
    create_jj ()
      ~st ~ev ~div:Intermediate ~head:_bivas
      ~judges_leaders:[_lea;_corbet;_alexis]
      ~judges_follows:[_mathilde;_alix;_popi]
  in
  let _jj_adv =
    create_jj ()
      ~st ~ev ~div:Advanced ~head:_riri
      ~judges_leaders:[_filam;_pbk;_dom]
      ~judges_follows:[_lisa;_marianne;_gaelle]
  in
  *)

  (* Strictly w/ division *)
  let _strictly_novice =
    create_strictly ()
      ~name:"Strictly Initié"
      ~st ~ev ~head:_emilie
      ~judges:[_augustin; _dom; _lisa]
      ~bibs:("strictly_novice.tsv", _find_dancer)
  in
  let _strictly_inter =
    create_strictly ()
      ~name:"Strictly Inter"
      ~st ~ev ~head:_lea
      ~judges:[_berton; _corbet; _romain]
      ~bibs:("strictly_inter.tsv", _find_dancer)
  in
  let _strictly_inter =
    create_strictly ()
      ~name:"Strictly Avancé"
      ~st ~ev ~head:_marianne
      ~judges:[_filam; _gaelle; _riri]
      ~bibs:("strictly_adv.tsv", _find_dancer)
  in


  let _switch =
    create_switch_jj ()
      ~name:"Switch J&J"
      ~st ~ev ~head:_romain
      ~judges:[_lea; _theo; _alexis]
      ~bibs:("switch.tsv", _find_dancer)
  in

  let _steal =
    create_triple ()
      ~name:"Steal"
      ~st ~ev ~head:_gaelle
      ~judges:[_filam; _marianne; _camille]
      ~bibs:("steal.tsv", _find_dancer)
  in

  let _double_trouble =
    create_triple ()
      ~name:"Double Trouble"
      ~st ~ev ~head:_emilie
      ~judges:[_corbet; _alix; _lisa]
      ~bibs:("trouble.tsv", _find_dancer)
  in

  ()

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
    "--user-db", Arg.Set_string user_path, "user db path";
  ] in
  Arg.parse args anon_fun usage_msg;
  let st = Db.State.mk ~init:true ~user_path:!user_path ~main_path:!main_path in
  exec ~st ()

