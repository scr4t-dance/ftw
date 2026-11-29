
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax
open! Html

(* Admin panel *)
(* ************************************************************************* *)

let comp_infos comp =
  div [class_ "row py-3"] [
    h5 [] [txt "Infos"];
    div [class_ "row"] [
      div [class_ "col"] [
        txt "Kind: %s" (Display.kind (Lib.Competition.kind comp));
      ];
      div [class_ "col"] [
       txt "Category: %s" (Display.category (Lib.Competition.category comp));
      ];
      div [class_ "col"] [
        txt "Status: %s" (Display.comp_status comp);
      ];
    ];
    div [class_ "row"] [
      div [class_ "col"] [
        txt "Leaders: %d" (Lib.Competition.n_leaders comp);
      ];
      div [class_ "col"] [
        txt "Followers: %d" (Lib.Competition.n_follows comp);
      ];
      div [class_ "col"] [
        txt "Switchs: %d" (Lib.Competition.n_switchs comp);
      ];
      div [class_ "col"] [
        a [path_attr href Paths.Page.comp_bibs (Lib.Competition.id comp)] [txt "bibs"];
      ];
    ];
  ]

let count_bibs bibs =
  let n_leaders, n_followers, n_switchs =
    List.fold_left (fun (n_l, n_f, n_s) (_bib, target) ->
      match (target : _ Lib.Target.any) with
      | Any Single { target = _; role = Leader; } -> (n_l + 1, n_f, n_s)
      | Any Single { target = _; role = Follower; } -> (n_l, n_f + 1, n_s)
      | Any Single { target = _; role = Switch; } -> (n_l, n_f, n_s + 1)
      | Any Couple _ -> (n_l + 1, n_f + 1, n_s)
      | Any Trouple _ -> n_l, n_f, n_s + 3
    ) (0,0,0) bibs
  in
  n_leaders, n_followers, n_switchs

let phase_item_status phase =
  match Lib.Phase.status phase with
  | Inactive -> "list-group-item-dark"
  | Setup -> "list-group-item-warning"
  | Progress -> "list-group-item-primary"
  | Scoring -> "list-group-item-danger"
  | Finished -> "list-group-item-success"

let admin_panel_setup ~comp =
  [
    comp_infos comp;
  ]

let admin_panel_registration ~comp =
  [
    comp_infos comp;
    button
      [ class_ "btn btn-success"; path_attr Hx.get Paths.Htmx.comp_distrib (Lib.Competition.id comp);
        Hx.confirm "Ready ?" ]
      [ txt "Start Bib Distribution !" ];
  ]

let admin_panel_distrib ~comp ~bibs =
  let n_leaders, n_followers, n_switchs = count_bibs bibs in
  [
    comp_infos comp;
    div [class_ "row border-top border-2 my-2 py-2"] [
      h5 [] [txt "Bib Count"];
      div [class_ "col"] [
        txt "Leaders : %d" n_leaders;
      ];
      div [class_ "col"] [
        txt "Followers : %d" n_followers;
      ];
      div [class_ "col"] [
        txt "Switchs : %d" n_switchs;
      ];
    ];
    div [class_ "row px-2 py-2"] [
      button [ class_ "btn btn-primary mx-3";
               path_attr Hx.get Paths.Htmx.comp_start (Lib.Competition.id comp);
               Hx.confirm "Confirm competition start (after the start, no new bibs may be added)"; ]
      [txt "Start Competition !"]
    ];
  ]

let admin_panel_progress ~comp ~phases =
  [
    comp_infos comp;
    ul [class_ "list-group"] (
      List.map (fun phase ->
        li [class_ "list-group-item %s" (phase_item_status phase)] [
          a
            [path_attr href Paths.Page.phase (Lib.Phase.id phase)]
            [txt "%s - %s" (Display.round_name phase) (Display.phase_status phase)];
        ]
      ) phases
    )
  ]

let admin_panel status =
  div [class_ "row border border-2 rounded mx-3 my-3 p-2 d-print-none"] (
    h4 [] [txt "Admin panel"] ::
    begin match status with
     | `Setup comp -> admin_panel_setup ~comp;
     | `Registration comp -> admin_panel_registration ~comp
     | `Distribution (comp, bibs) -> admin_panel_distrib ~comp ~bibs
     | `Progress (comp, phases) -> admin_panel_progress ~comp ~phases
     | `Finished (comp, phases) -> admin_panel_progress ~comp ~phases
    end
  )


(* Endpoints *)
(* ************************************************************************* *)

let admin_comp_distrib : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.comp_distrib
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st comp_id ->
        render @@
        let* comp = Api.Competition.get ~st ?user comp_id in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* comp =
          match Lib.Competition.status comp with
          | Registration -> ok @@ Lib.Competition.with_status Distribution comp
          | _ -> err @@ Lib.Error.Internal (msg "")
        in
        let* () = Api.Competition.update ~st ?user ~ev comp in
        ok @@ `Refresh (Lwt.return ())
      )

let admin_comp_start : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.comp_start
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st comp_id ->
        render @@
        let* comp = Api.Competition.get ~st ?user comp_id in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* comp, targets =
          match Lib.Competition.status comp with
          | Distribution ->
            let comp = Lib.Competition.with_status Progress comp in
            let* bibs = Api.Bib.get_all ~st ?user comp in
            let targets = List.map snd bibs in
            let n_leaders, n_follows, n_switchs =
              List.fold_left (fun (n_l, n_f, n_s) target ->
                  match (target : _ Lib.Target.any) with
                  | Any Single { role = Leader; _ } -> (n_l + 1, n_f, n_s)
                  | Any Single { role = Follower; _ } -> (n_l, n_f + 1, n_s)
                  | Any Single { role = Switch; _ } -> (n_l, n_f, n_s + 1)
                  | Any Couple _ -> (n_l + 1, n_f + 1, n_s)
                  | Any Trouple _ -> n_l, n_f, n_s + 3
                ) (0,0,0) targets
            in
            let comp = Lib.Competition.with_n ~leaders:n_leaders ~followers:n_follows ~switchs:n_switchs comp in
            let* () = Api.Competition.update ~st ?user ~ev comp in
            ok (comp, targets)
          | _ -> err @@ Lib.Error.Internal (msg "")
        in
        let* round : Lib.Round.t =
          (* TODO: do this more cleanly *)
          let n = Lib.Competition.round_count comp Prelims in
          if n <> 0 then ok Lib.Round.Prelims
          else begin
            let* prelims_opt = Api.Competition.round ~st ?user ~ev ~comp Lib.Round.Prelims in
            let* () =
              Option.fold prelims_opt
                ~none:(ok ()) ~some:(Api.Phase.clear_and_delete ~st ~ev ~comp ?user)
            in
            let* octofinals_opt = Api.Competition.round ~st ?user ~ev ~comp Lib.Round.Octofinals in
            let* () =
              Option.fold octofinals_opt
                ~none:(ok ()) ~some:(Api.Phase.clear_and_delete ~st ~ev ~comp ?user)
            in
            let* quarterfinals_opt = Api.Competition.round ~st ?user ~ev ~comp Lib.Round.Quarterfinals in
            let* () =
              Option.fold quarterfinals_opt
                ~none:(ok ()) ~some:(Api.Phase.clear_and_delete ~st ~ev ~comp ?user)
            in
            let* semifinals_opt = Api.Competition.round ~st ?user ~ev ~comp Lib.Round.Semifinals in
            let* () =
              Option.fold semifinals_opt
                ~none:(ok ()) ~some:(Api.Phase.clear_and_delete ~st ~ev ~comp ?user)
            in
            ok Lib.Round.Finals
          end
        in
        let* phase_opt = Api.Competition.round ~st ?user ~ev ~comp round in
        let* () =
          match phase_opt with
          | Some phase ->
            assert (Lib.Phase.status phase = Lib.Phase.Inactive);
            let phase = Lib.Phase.with_status Setup phase in
            let* () = Api.Heat.init ~st ?user ~ev ~comp ~phase targets in
            let* () = Api.Phase.update ~st ?user phase in
            ok ()
          | None ->
            err @@ (Lib.Error.Internal (msg ""))
        in
        ok @@ `Refresh (Lwt.return ())
      )

let page : Endpoint.t =
  Endpoint.get ()
    ~path:Paths.Page.comp ~root:(Event [])
    ~render:(fun (comp_id, status) ->
        [
          admin_panel status;
          div [class_ "row"] [
            div
              [ path_attr Hx.get Paths.Htmx.comp_view comp_id;
                Hx.swap "innerHTML"; Hx.trigger "intersect";]
              [
                div [class_ "spinnner spinner-border"; role `status] [
                  span [class_ "visually-hidden"] [txt "Loading..."]
                ]
              ]
          ]
        ]
      )
    ~query:(fun ~render ?user _req st comp_id ->
        render @@
        let* comp = Api.Competition.get ~st ?user comp_id in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* status =
          match Lib.Competition.status comp with
          | Setup -> ok @@ `Setup comp
          | Registration -> ok @@ `Registration comp
          | Distribution ->
            let* bibs = Api.Bib.get_all ~st ?user ~ev comp in
            ok @@ `Distribution (comp, bibs)
          | Progress ->
            let* phases = Api.Competition.phases ~st ?user ~ev comp in
            ok @@ `Progress (comp, phases)
          | Finished ->
            let* phases = Api.Competition.phases ~st ?user ~ev comp in
            ok @@ `Finished (comp, phases)
        in
        ok @@ Endpoint.Page { title = "Event"; body = (comp_id, status) }
      )


(* Main htmx view *)
(* ************************************************************************* *)

let bib_table bibs =
  table [class_ "table"] [
    thead [] [
      tr [] [
        td [] [txt "#"];
        td [] [txt "Target"];
      ]
    ];
    tbody [] (List.map (fun (bib, target) ->
      tr [] [
        td [] [txt "#%d" bib];
        td [] [txt "%s" (Display.target target)]
      ]
      ) bibs);
  ]

let bibs_singles bibs =
  table [class_ "table"] [
    thead [] [
      tr [] [
        td [] [txt "#"];
        td [] [txt "First Name"];
        td [] [txt "Last Name"];
      ]
    ];
    tbody [] (List.map (fun (bib, Lib.Target.Single { target; role = _; }) ->
      tr [] [
        td [] [txt "#%d" bib];
        td [] [txt "%s" (Lib.Dancer.first_name target)];
        td [] [txt "%s" (Lib.Dancer.last_name target)];
      ]
      ) bibs);
  ]

let bibs_view ~comp ~bibs =
  match Lib.Competition.kind comp with
  | Switch_JJ ->
    let bibs = List.sort (fun (b, _) (b', _) -> Lib.Id.compare b b') bibs in
    div [class_ "row"] [
      h3 [] [txt "Bibs"];
      div [class_ "col"] [
        h5 [] [txt "Switchs"];
        bibs_singles @@ List.map (function
            | bib, Lib.Target.Any (Single { role = Switch; _ } as target) -> (bib, target)
            | _ -> assert false
          ) bibs
      ]
    ]
  | Triple_threat ->
    let bibs = List.sort (fun (b, _) (b', _) -> Lib.Id.compare b b') bibs in
    div [class_ "row"] [
      h3 [] [txt "Bibs"];
      div [class_ "col"] [
        h5 [] [txt "Switchs"];
        bib_table @@ bibs
      ]
    ]
  | _ ->
    let bibs = List.sort (fun (b, _) (b', _) -> Lib.Id.compare b' b) bibs in
    let leaders, follows, couples =
      List.fold_left (fun (l, f, c) (bib, target) ->
          (* let target = Lib.Target.map_any ~f:(Db.Dancer.get ~st) target in *)
          match (target : _ Lib.Target.any) with
          | Any (Single { role = Leader; _ } as target) -> (bib, target) :: l, f, c
          | Any (Single { role = Follower; _ } as target) -> l, (bib, target) :: f, c
          | Any Couple _ -> l, f, (bib, target) :: c
          | Any _ -> assert false
        ) ([], [], []) bibs
    in
    div [class_ "row"] [
      h3 [] [txt "Bibs"];
      (match leaders, follows with
       | [], [] -> null []
       | _, _ ->
         div [class_ "row"] [
           div [class_ "col"] [
             h5 [] [txt "Leaders"];
             bibs_singles leaders;
           ];
           div [class_ "col"] [
             h5 [] [txt "Followers"];
             bibs_singles follows;
           ];
         ]
      );
      (match couples with
       | [] -> null []
       | _ ->
         div [class_ "row"] [
           div [class_ "col"] [
             h5 [] [txt "Couples"];
             bib_table couples;
           ]
         ]
      );
    ]

let target_row ?rank ~target () =
  match (target : _ Lib.Target.any) with
  | Any Couple { leader; follower; } ->
    tr [] [
      td [] (match rank with
            | Some r -> [txt "%d" (Lib.Rank.rank r)]
            | None -> []);
      td [] [txt "%s %s" (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)];
      td [] [txt "%s %s" (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)];
    ]
  | Any Single { target = dancer; role; } ->
    tr [] [
      td [] (match rank with
            | Some r -> [txt "%d" (Lib.Rank.rank r)]
            | None -> []);
      td [] (match role with
            | Leader -> [txt "%s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)]
            | Follower -> []
            | Switch -> []);
      td [] (match role with
            | Follower -> [txt "%s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)]
            | Leader -> []
            | Switch -> []);
    ]
  | _ -> assert false (* TODO: print trouples *)

let table_of_ranking (finals_ranking : Lib.Dancer.t Lib.Target.any Lib.Ranking.One.t) =
  table [class_ "table table-striped"] [
    thead [] [
      tr [][
        th [] [txt "Rank"];
        th [] [txt "Leader"];
        th [] [txt "Follower"];
      ]
    ];
    tbody [] (
      Array.to_list @@ CCArray.flat_map (fun ranked ->
      match (ranked : _ Lib.Ranking.One.ranked) with
      | None -> [| |]
      | Ranked { rank; target; } ->
        [| target_row ~rank ~target () |]
      | Tie { rank; tie; } ->
        Array.mapi (fun i target ->
          let rank = if i = 0 then Some rank else None in
          target_row ?rank ~target ()
        ) tie
      ) finals_ranking.ranks)
  ]

let htmx_view : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.comp_view 
    ~render:(fun status ->
        match status with
        | `Setup -> [txt "Setup in progress..."]
        | `Registration -> [txt "Registration in progress..."]
        | `Distribution (comp, bibs) -> [bibs_view ~comp ~bibs]
        | `Progress phase ->
          [div
             [ path_attr Hx.get Paths.Htmx.phase_view (Lib.Phase.id phase);
               Hx.swap "innerHTML"; Hx.trigger "revealed once";]
             [
               div [class_ "spinnner spinner-border"; role `status] [
                 span [class_ "visually-hidden"] [txt "Loading..."]
               ]
             ]
          ]
        | `Finished () ->
          [txt "TODO: ranking table"]
      )
    ~query:(fun ~render ?user _req st comp_id ->
        render @@
        let* comp = Api.Competition.get ~st ?user comp_id in
        match Lib.Competition.status comp with
        | Setup -> ok @@ `Body `Setup
        | Registration -> ok @@ `Body `Registration
        | Distribution ->
          let* bibs = Api.Bib.get_all ~st ?user comp in
          let* bibs =
            bibs
            |> List.map (fun (bib, target) ->
                let* target = Lib.Target.map_any' ~f:(Api.Dancer.get ~st ?user) target in
                ok @@ (bib, target))
            |> Result.List.all
          in
          ok @@ `Body (`Distribution (comp, bibs))
        | Progress ->
          let* phases = Api.Competition.phases ~st ?user comp in
          let rec find_phase = function
            | [] -> err @@ Lib.Error.Internal (msg "")
            | [last] -> ok last
            | phase :: r ->
              if Lib.Phase.status phase <> Lib.Phase.Finished
              then ok phase
              else find_phase r
          in
          let* phase = find_phase phases in
          ok @@ `Body (`Progress phase)
        | Finished ->
          ok @@ `Body (`Finished ())
      )
