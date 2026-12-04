
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Html
open! Syntax


(* ADMIN panel *)
(* ************************************************************************* *)

let judge_link judge =
  a
    [ path_attr href Paths.Page.dancer (Lib.Dancer.id judge) ]
    [ txt "%s %s" (Lib.Dancer.first_name judge) (Lib.Dancer.last_name judge)]

let judge_list l =
  ul [class_ "list-group"] (
    List.map (fun judge ->
      li [class_ "list-group-item"] [
        judge_link judge
      ]
      ) l
  )

let judge_infos ~phase panel =
  match (panel : Lib.Dancer.t Lib.Judge.panel) with
  | Switch _ -> [ txt "TODO: switch judges panel" ]
  | Couples { head = _; couples = _; } -> [ txt "TODO: couples judges panel" ]
  | Trouples { head = _; trouples = _; } -> [ txt "TODO: trouples judges panel" ]
  | Singles { head; leaders; followers; } ->
    [
      div [class_ "row"] [
        div [class_ "row py-3"] [
          txt "Head Judge artefacts : %s" (Display.artefact_descr (Lib.Phase.head_judge_artefact_descr phase));
        ];
        div [class_ "row"] [
          div [class_ "col-6"] [
            judge_list (match head with Some h -> [h] | None -> []);
          ]
        ]
      ];
      div [class_ "row"] [
        div [class_ "row py-3"] [
          txt "Judge artefacts : %s" (Display.artefact_descr (Lib.Phase.judge_artefact_descr phase));
        ];
        div [class_ "row"] [
          div [class_ "col-6"] [txt "Leaders"; judge_list leaders];
          div [class_ "col-6"] [txt "Followers"; judge_list followers];
        ];
      ]
    ]


let phase_infos ~phase panel =
  div [class_ "row py-3 border-bottom"] (
    [ h5 [] [txt "Infos"] ] @
    ( judge_infos ~phase panel) @
    []
  )

let heat_regen_form ~csrf_tag ~phase =
  form
    [path_attr Hx.post Paths.Htmx.phase_regen (Lib.Phase.id phase); Hx.swap "none"; ]
    [
      csrf_tag;
      div [class_ "row py-3 border-top"] [
        div [class_ "col-2"] [txt "Early dancers"];
        div [class_ "col-2"] [input [type_ "number"; class_ "form-control"; name "early_n"; value "0"]];
        div [class_ "col-6"] [input [type_ "text"; class_ "form-control"; name "early"; placeholder "1,2,3"]];
      ];
      div [class_ "row py-3"] [
        div [class_ "col-2"] [txt "Late dancers"];
        div [class_ "col-2"] [input [type_ "number"; class_ "form-control"; name "late_n"; value "0"]];
        div [class_ "col-6"] [input [type_ "text"; class_ "form-control"; name "late"; placeholder "1,2,3"]];
      ];
      div [class_ "row py-3 border-bottom"] [
        div [class_ "col-2"] [txt "Heat size"];
        div [class_ "col-2"] [input [type_ "number"; class_ "form-control"; name "min"; placeholder "6"]];
        div [class_ "col-2"] [input [type_ "number"; class_ "form-control"; name "max"; placeholder "10"]];
        div [class_ "col-2"] [button [class_ "btn btn-primary"; type_ "submit"] [txt "Generate Heats"]];
      ]
    ]

let dancer_list_parser s =
  try
    Ok (
      String.split_on_char ',' s
      |> List.map String.trim
      |> List.filter (fun s -> String.length s > 0)
      |> List.map int_of_string)
  with Failure _ -> Error "not an int"


let heat_regen_htmx : Endpoint.t =
  let form =
    let open Form in
    let* min = required (int ~min:0) "min" in
    let+ early_n = required ~default:0 (int ~min:0) "early_n"
    and+ early_d = required dancer_list_parser "early"
    and+ late_n = required ~default:0 (int ~min:0) "late_n"
    and+ late_d = required dancer_list_parser "late"
    and+ max = required (int ~min) "max"
    in
    (min, max, (early_n, early_d), (late_n, late_d))
  in
  Endpoint.htmx_post ()
    ~path:Paths.Htmx.phase_regen
    ~render:(fun () -> [])
    ~query:(fun ~render ?user req st phase_id ->
        let%lwt form_result = Endpoint.form_parse ~form req in
        render @@
        let* (min, max, early, late) = form_result in
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* () = Api.Heat.regen ~st ?user ~ev ~comp ~phase (min, max, early, late) in
        ok @@ `Trigger "PhaseViewUpdate"
      )

let one_heat_pairing_form_switch ~dancer_map ~bib_map i (heat : Lib.Heat.switch) =
  match heat.dancers with
  | [] -> null []
  | switchs ->
    let right_options left_target_id =
      List.filter_map (fun right_target ->
          let right_target_id = Lib.Target.With_id.id right_target in
          let right_target = Lib.Target.With_id.target right_target in
          let right = Lib.Id.Map.find (Lib.Target.Single.dancer right_target) dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.Any right_target) bib_map in
          if Lib.Id.equal left_target_id right_target_id
          then None
          else Some (bib, right_target_id, right)
        ) switchs
      |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
      |> List.map (fun (bib, follow_target_id, follower) ->
          option [value "%d" follow_target_id] "#%d - %s %s" bib (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)) 
    in
    div [class_ "row"] [
      h5 [] [txt "Heat %d" i];
      table [] (
        List.map (fun left_target ->
            let left_target_id = Lib.Target.With_id.id left_target in
            let left_target = Lib.Target.With_id.target left_target in
            let left = Lib.Id.Map.find (Lib.Target.Single.dancer left_target) dancer_map in
            let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.Any left_target) bib_map in
            bib, left_target_id, left
          ) switchs
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, left_target_id, left) ->
            tr [] [
              td [] [txt "#%d - %s %s" bib (Lib.Dancer.first_name left) (Lib.Dancer.last_name left)];
              td [] [
                select
                  [class_ "form-select"; name "switch-%d-%d" left_target_id i;]
                  (option [value "0"] "--" :: right_options left_target_id)
              ];
            ])
      )
    ]

let one_heat_pairing_form_regular ~dancer_map ~bib_map i (heat : Lib.Heat.regular) =
  match heat.leaders, heat.followers, heat.couples with
  | [], [], [] -> null []
  | leaders, followers, _ ->
    let n_l = List.length leaders in
    let n_f = List.length followers in

    if n_l = 0 && n_f = 0 then begin
      null []
    end else if n_l = 0 then begin
      let leader_options =
        List.map (fun couple_target ->
          let leader_id = Lib.Target.With_id.target couple_target |> Lib.Target.Couple.leader in
          let leader = Lib.Id.Map.find leader_id dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.(Any (Single { target = leader_id; role = Leader }))) bib_map in
          bib, leader_id, leader
          ) heat.couples
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, leader_id, leader) ->
            option [value "%d" leader_id] "#%d - %s %s" bib (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)) 
      in
      div [class_ "row"] [
        h5 [] [txt "Heat %d" i];
        table [] (
        List.map (fun follower_target ->
          let follower_target_id = Lib.Target.With_id.id follower_target in
          let follower_target = Lib.Target.With_id.target follower_target in
          let follower = Lib.Id.Map.find (Lib.Target.Single.dancer follower_target) dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.Any follower_target) bib_map in
          bib, follower_target_id, follower
        ) followers
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, follower_target_id, follower) ->
          tr [] [
            td [] [
              select 
               [class_ "form-select"; name "follower-%d-%d" follower_target_id i;]
               (option [value "0"] "--" :: leader_options)
            ];
            td [] [txt "#%d - %s %s" bib (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)];
          ])
        )
      ]
    end else if n_f = 0 then begin
      let follow_options =
        List.map (fun couple_target ->
          let follower_id = Lib.Target.With_id.target couple_target |> Lib.Target.Couple.follower in
          let follower = Lib.Id.Map.find follower_id dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.(Any (Single { target = follower_id; role = Follower }))) bib_map in
          bib, follower_id, follower
          ) heat.couples
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, follow_id, follower) ->
            option [value "%d" follow_id] "#%d - %s %s" bib (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)) 
      in
      div [class_ "row"] [
        h5 [] [txt "Heat %d" i];
        table [] (
        List.map (fun leader_target ->
          let leader_target_id = Lib.Target.With_id.id leader_target in
          let leader_target = Lib.Target.With_id.target leader_target in
          let leader = Lib.Id.Map.find (Lib.Target.Single.dancer leader_target) dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.Any leader_target) bib_map in
          bib, leader_target_id, leader
        ) leaders
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, leader_target_id, leader) ->
          tr [] [
            td [] [txt "#%d - %s %s" bib (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)];
            td [] [
              select 
               [class_ "form-select"; name "leader-%d-%d" leader_target_id i;]
               (option [value "0"] "--" :: follow_options)
            ];
          ])
        )
      ]
    end else begin
      let follow_options =
        List.map (fun follower_target ->
          let follow_target_id = Lib.Target.With_id.id follower_target in
          let follower_target = Lib.Target.With_id.target follower_target in
          let follower = Lib.Id.Map.find (Lib.Target.Single.dancer follower_target) dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.Any follower_target) bib_map in
          bib, follow_target_id, follower
          ) followers
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, follow_target_id, follower) ->
            option [value "%d" follow_target_id] "#%d - %s %s" bib (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)) 
      in
      div [class_ "row"] [
        h5 [] [txt "Heat %d" i];
        table [] (
        List.map (fun leader_target ->
          let leader_target_id = Lib.Target.With_id.id leader_target in
          let leader_target = Lib.Target.With_id.target leader_target in
          let leader = Lib.Id.Map.find (Lib.Target.Single.dancer leader_target) dancer_map in
          let bib = Option.get @@ Db.Bib.TMap.find_opt (Lib.Target.Any leader_target) bib_map in
          bib, leader_target_id, leader
        ) leaders
        |> List.sort (fun (b, _, _) (b', _, _) -> Lib.Id.compare b b')
        |> List.map (fun (bib, leader_target_id, leader) ->
          tr [] [
            td [] [txt "#%d - %s %s" bib (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)];
            td [] [
              select
               [class_ "form-select"; name "pair-%d-%d" leader_target_id i;]
               (option [value "0"] "--" :: follow_options)
            ];
          ])
        )
      ]
    end

let heat_pairing_form ~csrf_tag ~phase ~dancer_map ~bib_map (heat : Lib.Heat.t) =
  match heat with
  | Regular heats ->
    form
      [path_attr Hx.post Paths.Htmx.phase_pairing (Lib.Phase.id phase); Hx.swap "none"; ]
      (
        csrf_tag ::
        List.mapi (one_heat_pairing_form_regular ~bib_map ~dancer_map) (heats.unallocated :: Array.to_list heats.heats)
        @ [
          div [class_ "row m-3 py-2"] [button [class_ "btn btn-primary"; type_ "submit"] [txt "Save pairings"]]
        ]
      )
  | Switch heats ->
    form
      [path_attr Hx.post Paths.Htmx.phase_pairing (Lib.Phase.id phase); Hx.swap "none"; ]
      (
        csrf_tag ::
        List.mapi (one_heat_pairing_form_switch ~bib_map ~dancer_map) (heats.unallocated :: Array.to_list heats.heats)
        @ [
          div [class_ "row m-3 py-2"] [button [class_ "btn btn-primary"; type_ "submit"] [txt "Save pairings"]]
        ]
      )
  | _ -> null []

let extract_target_single_dancer_id ~st ?user ~ev ~comp ~phase target_id =
  let* target = Api.Heat.get_one ~st ?user ~ev ~comp ~phase target_id in
  match target with
  | Any Single { target; role = _; } -> ok target
  | _ -> assert false (* TODO: proper error *)

let heat_pair_htmx : Endpoint.t =
  Endpoint.htmx_post ()
    ~path:Paths.Htmx.phase_pairing
    ~render:(fun () -> [])
    ~query:(fun ~render ?user req st phase_id ->
        let%lwt form_results = Endpoint.get_form_data req in
        render @@
        let* form_results in
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* _l =
          Result.List.all @@ List.map (fun (form_field, form_value) ->
              match String.split_on_char '-' form_field with
              | ["switch"; leader_target_id; heat]
              | ["pair"; leader_target_id; heat] ->
                let heat = int_of_string heat in
                let leader_target_id = int_of_string leader_target_id in
                let follow_target_id = int_of_string form_value in
                if follow_target_id = 0 then ok ()
                else begin
                  Logs.debug (fun k->k "Pairing %d - %d" leader_target_id follow_target_id);
                  let* leader = extract_target_single_dancer_id ~st ?user ~ev ~comp ~phase leader_target_id in
                  let* follower = extract_target_single_dancer_id ~st ?user ~ev ~comp ~phase follow_target_id in
                  let* () = Api.Heat.delete_one ~st ?user ~ev ~comp ~phase leader_target_id in
                  let* () = Api.Heat.delete_one ~st ?user ~ev ~comp ~phase follow_target_id in
                  let* () = Api.Heat.add_couple ~st ?user ~ev ~comp ~phase ~heat ~leader ~follower () in
                  ok ()
                end
              | ["leader"; leader_target_id; heat] ->
                let heat = int_of_string heat in
                let leader_target_id = int_of_string leader_target_id in
                let follower = int_of_string form_value in
                if follower = 0 then ok ()
                else begin
                  let* leader = extract_target_single_dancer_id ~st ?user ~ev ~comp ~phase leader_target_id in
                  let* () = Api.Heat.delete_one ~st ?user ~ev ~comp ~phase leader_target_id in
                  let* () = Api.Heat.add_couple ~st ?user ~ev ~comp ~phase ~heat ~leader ~follower () in
                  ok ()
                end
              | ["follower"; follower_target_id; heat] ->
                let heat = int_of_string heat in
                let follower_target_id = int_of_string follower_target_id in
                let leader = int_of_string form_value in
                if leader = 0 then ok ()
                else begin
                  let* follower = extract_target_single_dancer_id ~st ?user ~ev ~comp ~phase follower_target_id in
                  let* () = Api.Heat.delete_one ~st ?user ~ev ~comp ~phase follower_target_id in
                  let* () = Api.Heat.add_couple ~st ?user ~ev ~comp ~phase ~heat ~leader ~follower () in
                  ok ()
                end
              | _ -> err @@ Lib.Error.Internal (msg "TODO")
            ) form_results
        in
        ok @@ `Refresh (Lwt.return ())
      )


let phase_start_htmx : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.phase_start
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st phase_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        match Lib.Phase.status phase with
        | Setup ->
          let phase = Lib.Phase.with_status Progress phase in
          let* () = Api.Phase.update ~st ?user ~ev ~comp phase in
          ok @@ `Refresh (Lwt.return ())
        | _ -> err @@ Lib.Error.Internal (msg "TODO")
      )

let phase_score_htmx : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.phase_scoring
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st phase_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        match Lib.Phase.status phase with
        | Progress ->
          let phase = Lib.Phase.with_status Scoring phase in
          let* () = Api.Phase.update ~st ?user ~ev ~comp phase in
          ok @@ `Refresh (Lwt.return ())
        | _ -> err @@ Lib.Error.Internal (msg "TODO")
      )

let phase_finish_htmx : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.phase_finish
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st phase_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        match Lib.Phase.round phase with
        | Finals -> assert false (* TODO: do something *)
        | _ ->
          let next_round, n = Lib.Competition.next_round comp (Some (Lib.Phase.round phase)) in
          let* next_phase_opt = Api.Competition.round ~st ?user ~ev ~comp next_round in
          let next_phase = Option.get next_phase_opt in
          let ranking = Api.Phase.Ranking.compute ~st:(Api.State.db st) ~comp ~phase in
          begin match Api.Phase.Ranking.targets_in_range ranking (Lib.Rank.mk 1) (Lib.Rank.mk n) with
            | None -> assert false
            | Some promoted_target_ids ->
              let* promoted_targets =
                List.map (Api.Heat.get_one ~st ?user ~ev ~comp ~phase) promoted_target_ids
                |> Result.List.all
              in
              let* () = Api.Heat.init ~st ?user ~ev ~comp ~phase:next_phase promoted_targets in
              let next_phase = Lib.Phase.with_status Setup next_phase in
              let phase = Lib.Phase.with_status Finished phase in
              let* () = Api.Phase.update ~st ?user ~ev ~comp next_phase in
              let* () = Api.Phase.update ~st ?user ~ev ~comp phase in
              (* TODO: redirect toward the new pahse webpage *)
              ok @@ `Refresh (Lwt.return ())
          end)

let admin_panel_setup ~csrf_tag ~phase panel =
  [
    phase_infos ~phase panel;
    heat_regen_form ~csrf_tag ~phase;
    button
      [ class_ "btn btn-success"; path_attr Hx.get Paths.Htmx.phase_start (Lib.Phase.id phase);
        Hx.confirm "Ready ?" ]
      [ txt "Start Heats !" ];
  ]

let admin_panel_progress ~csrf_tag ~comp ~phase ~dancer_map ~bib_map panel heats =
  [
    phase_infos ~phase panel;
    (match Lib.Competition.kind comp, Lib.Phase.round phase with
     | Switch_JJ, Finals
     | Jack_and_Jill, Finals
     | High_low _, Prelims ->
       heat_pairing_form ~csrf_tag ~phase ~dancer_map ~bib_map heats
     | _ -> null []
    );
    div [class_ "row"] [
        button
          [ class_ "btn btn-success m-3"; path_attr Hx.get Paths.Htmx.phase_scoring (Lib.Phase.id phase);
            Hx.confirm "Sure ?" ]
          [ txt "Start Scoring" ];
    ];
  ]

let admin_panel_scoring ~phase panel =
  [
    phase_infos ~phase panel;
    button
      [ class_ "btn btn-success"; path_attr Hx.get Paths.Htmx.phase_finish (Lib.Phase.id phase);
        Hx.confirm "Sure ?" ]
      [ txt "Finish phase" ];
  ]

let admin_panel status =
  div [class_ "row border border-2 rounded mx-3 my-3 p-2 d-print-none"] (
    h4 [] [txt "Admin panel"] ::
    (match status with
     | `Inactive -> []
     | `Setup (csrf_tag, phase, panel) ->
       admin_panel_setup ~csrf_tag ~phase panel
     | `Progress (csrf_tag, comp, phase, dancer_map, bib_map, panel, heats) ->
       admin_panel_progress ~csrf_tag ~comp ~phase ~dancer_map ~bib_map panel heats
     | `Scoring (phase, panel) ->
       admin_panel_scoring ~phase panel
     | `Finished -> []
    )
  )


(* Main page *)
(* ************************************************************************* *)

let page : Endpoint.t =
  Endpoint.get ()
    ~path:Paths.Page.phase ~root:(Event [])
    ~render:(fun (phase, status) ->
        [
          admin_panel status;
          div [class_ "row"] [
            div
              [ path_attr Hx.get Paths.Htmx.phase_view (Lib.Phase.id phase);
                Hx.swap "innerHTML"; Hx.trigger "intersect, PhaseViewUpdate from:body";]
              [
                div [class_ "spinnner spinner-border"; role `status] [
                  span [class_ "visually-hidden"] [txt "Loading..."]
                ]
              ]
          ]
        ]
      )
    ~query:(fun ~render ?user req st phase_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* panel =
          let* panel = Api.Panel.get ~st ?user ~ev ~comp phase in
          let@? () = __POS__ %> msg "Fetching judge panel members" in
          ok @@ Lib.Judge.map panel ~f:(fun dancer_id ->
              unwrap @@ Api.Dancer.get ~st ?user dancer_id)
        in
        let* status =
          match Lib.Phase.status phase with
          | Inactive -> ok @@ `Inactive
          | Setup -> ok @@ `Setup (csrf_tag req, phase, panel)
          | Progress ->
            let* dancer_map = Api.Dancer.map ~st ?user () in
            let* bib_map = Api.Bib.get_map ~st ?user ~ev comp in
            let* heats = Api.Heat.get ~st ?user ~ev ~comp phase in
            ok @@ `Progress (csrf_tag req, comp, phase, dancer_map, bib_map, panel, heats)
          | Scoring -> ok @@ `Scoring (phase, panel)
          | Finished -> ok `Finished
        in
        ok @@ Endpoint.Page { title = "Phase"; body = (phase, status); }
      )




(* Htmx view *)
(* ************************************************************************* *)

let heat_table_singles ~dancer_map ~bib_map ~role ~passages targets =
  let dancers =
    List.map (fun target_with_id ->
      let target = Lib.Target.With_id.target target_with_id in
      let Lib.Target.Single { target = dancer_id; role = _; } = target in
      let dancer = Lib.Id.Map.find dancer_id dancer_map in
      let bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any target) bib_map in
      let passage : Lib.Heat.passage_kind =
        try Lib.Id.Map.find dancer_id passages
        with Not_found -> Only
      in
      bib_opt, passage, dancer
    ) targets
    |> List.sort (fun (b, _, _) (b', _, _) -> CCOrd.option Lib.Id.compare b b')
  in
  div [class_ "col-6"] [
    h5 [] [txt "%s" (match (role : Lib.Role.t) with Leader -> "Leader" | Follower -> "Follower" | Switch -> "Switch")];
    table [class_ "table table-hover"] (
      thead [] [
        tr [] [
          th [] [txt "#"];
          th [] [txt "First Name"];
          th [] [txt "Last Name"];
        ];
      ] ::
      (List.map (fun (bib_opt, passage, dancer) ->
        match bib_opt with
        | Some bib ->
          let star =
            match (passage : Lib.Heat.passage_kind) with
            | Multiple { nth = 1 } -> "*"
            | _ -> ""
          in
          tr [class_ "%s" (match passage with Multiple {nth} when nth > 1 -> "table-active" | _ -> "")] [
            td [] [txt "#%d" bib];
            td [] [txt "%s%s" (Lib.Dancer.first_name dancer) star];
            td [] [txt "%s%s" (Lib.Dancer.last_name dancer) star];
          ]
        | None ->
          tr [] [
            td
              [colspan 3; class_ "text-danger"]
              [txt "Missing bib for %s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)]
          ]
        ) dancers)
    );
  ]

let heat_table_couples ~switch ~dancer_map ~bib_map targets =
  let couples =
    List.map (fun target_with_id ->
      let target = Lib.Target.With_id.target target_with_id in
      let Lib.Target.Couple { leader; follower; } = target in

      let leader_bib_opt, follower_bib_opt =
        match Db.Bib.TMap.find_opt (Any target) bib_map with
        | None ->
          let leader_bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = leader; role = if switch then Switch else Leader; })) bib_map in
          let follower_bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = follower; role = if switch then Switch else Follower; })) bib_map in
          leader_bib_opt, follower_bib_opt
        | Some _bib as bib_opt ->
          bib_opt, bib_opt
        in

      let leader = Lib.Id.Map.find leader dancer_map in
      let follower = Lib.Id.Map.find follower dancer_map in
      leader_bib_opt, leader, follower_bib_opt, follower
    ) targets
    |> List.sort (fun (b, _, _, _) (b', _, _, _) -> CCOrd.option Lib.Id.compare b b')
  in
  div [class_ "col-12"] [
    h5 [] [txt "Couples"];
    table [class_ "table table-hover"] (
      thead [] [
        tr [] [
          th [] [txt "#"];
          th [] [txt "Leader"];
          th [] [txt "#"];
          th [] [txt "Follower"];
        ];
      ] ::
      (List.map (fun (leader_bib_opt, leader, follower_bib_opt, follower) ->
        match leader_bib_opt, follower_bib_opt with
        | Some lbib, Some fbib ->
          tr [] [
            td [] [txt "#%d" lbib];
            td [] [txt "%s %s" (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)];
            td [] [txt "#%d" fbib];
            td [] [txt "%s %s" (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)];
          ]
        | _ ->
          tr [] [
            td
              [colspan 3; class_ "text-danger"]
              [txt "Missing bib for %s %s & %s %s"
                (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)
                (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)]
          ]
        ) couples)
    );
  ]

let heat_table_trouples ~dancer_map ~bib_map targets =
  let trouples =
    List.map (fun target_with_id ->
      let target = Lib.Target.With_id.target target_with_id in
      let Lib.Target.Trouple { target1; target2; target3; } = target in

      let target1_bib_opt, target2_bib_opt, target3_bib_opt =
        match Db.Bib.TMap.find_opt (Any target) bib_map with
        | None ->
          let target1_bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = target1; role = Switch; })) bib_map in
          let target2_bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = target2; role = Switch; })) bib_map in
          let target3_bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = target3; role = Switch; })) bib_map in
          target1_bib_opt, target2_bib_opt, target3_bib_opt
        | Some _bib as bib_opt ->
          bib_opt, bib_opt, bib_opt
        in

      let target1 = Lib.Id.Map.find target1 dancer_map in
      let target2 = Lib.Id.Map.find target2 dancer_map in
      let target3 = Lib.Id.Map.find target3 dancer_map in
      target1_bib_opt, target1, 
      target2_bib_opt, target2, 
      target3_bib_opt, target3
    ) targets
    |> List.sort (fun (b, _, _, _, _, _) (b', _, _, _, _, _) -> CCOrd.option Lib.Id.compare b b')
  in
  div [class_ "col-12"] [
    h5 [] [txt "Trouples"];
    table [class_ "table table-hover"] (
      thead [] [
        tr [] [
          th [] [txt "#"];
          th [] [txt "Dancer 1"];
          th [] [txt "#"];
          th [] [txt "Dancer 2"];
          th [] [txt "#"];
          th [] [txt "Dancer 3"];
        ];
      ] ::
      (List.map (fun (target1_bib_opt, target1, target2_bib_opt, target2, target3_bib_opt, target3) ->
        match target1_bib_opt, target2_bib_opt, target3_bib_opt with
        | Some bib1, Some bib2, Some bib3 ->
          tr [] [
            td [] [txt "#%d" bib1];
            td [] [txt "%s %s" (Lib.Dancer.first_name target1) (Lib.Dancer.last_name target1)];
            td [] [txt "#%d" bib2];
            td [] [txt "%s %s" (Lib.Dancer.first_name target2) (Lib.Dancer.last_name target2)];
            td [] [txt "#%d" bib3];
            td [] [txt "%s %s" (Lib.Dancer.first_name target3) (Lib.Dancer.last_name target3)];
          ]
        | _ ->
          tr [] [
            td
              [colspan 6; class_ "text-danger"]
              [txt "Missing bib for %s %s & %s %s & %s %s"
                (Lib.Dancer.first_name target1) (Lib.Dancer.last_name target1)
                (Lib.Dancer.first_name target2) (Lib.Dancer.last_name target2)
                (Lib.Dancer.first_name target3) (Lib.Dancer.last_name target3)
              ]
          ]
        ) trouples)
    );
  ]

let switch_heat_view ~dancer_map ~bib_map ~i (heat : Lib.Heat.switch) =
  match heat.dancers, heat.couples with
  | [], [] -> null []
  | _ ->
    div [class_ "row py-3 border-bottom"] [
      (if i = 0 then
         h4
           [class_ "text-center text-danger"]
           [Dream_html.HTML.i [class_ "bi bi-exclamation-circle-fill"] []; txt "Unallocated"]
       else
         h4 [] [txt "Heat %d" i]
      );

      (match Lib.Misc.Lists.alternate heat.dancers with
       | _, _, Some _ ->
         assert (i = 0);
         div [class_ "row"] [
           heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~role:Switch heat.dancers;
         ]
       | [], [], None -> null []
       | left, right, None ->
         div [class_ "row"] [
           heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~role:Switch left;
           heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~role:Switch right;
         ]);

      (match heat.couples with
       | [] -> null []
       | _ ->
         div [class_ "row"] [
           heat_table_couples ~switch:true ~dancer_map ~bib_map heat.couples;
         ]
      );

      (if Lib.Id.Map.exists (fun _ passage ->
           match (passage : Lib.Heat.passage_kind) with
           | Multiple { nth } when nth <= 1 -> true | _ -> false) heat.passages then
         p [] [txt "* : dancers that will dance again in a later pool /\
                    danseurs qui dansent à nouveau dans une future poule"]
       else null []);
    ]

let regular_heat_view ~dancer_map ~bib_map ~i (heat : Lib.Heat.regular) =
  match heat.leaders, heat.followers, heat.couples with
  | [], [], [] -> null []
  | _ ->
    div [class_ "row py-3 border-bottom"] [
      (if i = 0 then
         h4
           [class_ "text-center text-danger"]
           [Dream_html.HTML.i [class_ "bi bi-exclamation-circle-fill"] []; txt "Unallocated"]
       else
         h4 [] [txt "Heat %d" i]
      );

      (match heat.leaders, heat.followers with
       | [], [] -> null []
       | _, _ ->
         div [class_ "row"] [
           heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~role:Leader heat.leaders;
           heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~role:Follower heat.followers;
         ]);

      (match heat.couples with 
       | [] -> null []
       | _ ->
         div [class_ "row"] [
           heat_table_couples ~switch:false ~dancer_map ~bib_map heat.couples;
         ]
      );

      (if Lib.Id.Map.exists (fun _ passage ->
           match (passage : Lib.Heat.passage_kind) with
           | Multiple { nth } when nth <= 1 -> true | _ -> false) heat.passages then
         p [] [txt "* : dancers that will dance again in a later pool /\
                    danseurs qui dansent à nouveau dans une future poule"]
       else null []);
    ]

let trouple_heat_view ~dancer_map ~bib_map ~i (heat : Lib.Heat.trouple) =
  match heat.trouples with
  | [] -> null []
  | _ ->
    div [class_ "row py-3 border-bottom"] [
      (if i = 0 then
         h4
           [class_ "text-center text-danger"]
           [Dream_html.HTML.i [class_ "bi bi-exclamation-circle-fill"] []; txt "Unallocated"]
       else
         h4 [] [txt "Heat %d" i]
      );

      div [class_ "row"] [
        heat_table_trouples ~dancer_map ~bib_map heat.trouples;

      ]
    ]

let switch_heats_view ~comp ~phase ~dancer_map ~bib_map ~unallocated heats =
  h4 [class_ "text-center"]
    [txt "%s - %s - Heats" (Display.competition_name comp) (Display.round_name phase)] ::
  List.mapi (fun i heat ->
      switch_heat_view ~dancer_map ~bib_map ~i heat
    ) (unallocated :: heats)

let regular_heats_view ~comp ~phase ~dancer_map ~bib_map ~unallocated heats =
  h4 [class_ "text-center"]
    [txt "%s - %s - Heats" (Display.competition_name comp) (Display.round_name phase)] ::
  List.mapi (fun i heat ->
      regular_heat_view ~dancer_map ~bib_map ~i heat
    ) (unallocated :: heats)

let trouple_heats_view ~comp ~phase ~dancer_map ~bib_map ~unallocated heats =
  h4 [class_ "text-center"]
    [txt "%s - %s - Heats" (Display.competition_name comp) (Display.round_name phase)] ::
  List.mapi (fun i heat ->
      trouple_heat_view ~dancer_map ~bib_map ~i heat
    ) (unallocated :: heats)

let heat_view ~comp ~phase ~dancer_map ~bib_map heat =
  match (heat : Lib.Heat.t) with
  | Switch { heats; unallocated; } ->
    let l = Array.to_list heats in
    switch_heats_view ~comp ~phase ~dancer_map ~bib_map ~unallocated l
  | Regular { heats; unallocated; } ->
    let l = Array.to_list heats in
    regular_heats_view ~comp ~phase ~dancer_map ~bib_map ~unallocated l
  | Trouples { heats; unallocated; } ->
    let l = Array.to_list heats in
    trouple_heats_view ~comp ~phase ~dancer_map ~bib_map ~unallocated l

let htmx_view : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.phase_view
    ~render:(fun status ->
        match status with
        | `Inactive -> [txt "Inactive"]
        | `Heat_view (comp, phase, dancer_map, bib_map, heat) ->
          heat_view ~comp ~phase ~dancer_map ~bib_map heat
        | `Scoring phase ->
          [
            div
              [ path_attr Hx.get Paths.Htmx.artefacts_view (Lib.Phase.id phase);
                Hx.swap "innerHTML"; Hx.trigger "revealed once";]
              [
                div [class_ "spinnner spinner-border"; role `status] [
                  span [class_ "visually-hidden"] [txt "Loading..."]
                ]
              ]
          ]

      )
    ~query:(fun ~render ?user _req st phase_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* status =
          match Lib.Phase.status phase with
          | Inactive -> ok `Inactive
          | Setup | Progress ->
            let* dancer_map = Api.Dancer.map ~st ?user () in
            let* bib_map = Api.Bib.get_map ~st ?user ~ev comp in
            let* heats = Api.Heat.get ~st ?user ~ev ~comp phase in
            ok @@ `Heat_view (comp, phase, dancer_map, bib_map, heats)
          | Scoring | Finished -> ok @@ `Scoring phase
        in
        ok @@ `Body status
      )

