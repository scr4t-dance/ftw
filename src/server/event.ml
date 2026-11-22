
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Html
open! Syntax

(* Admin panel display functions *)
(* ************************************************************************* *)

let titles ~ev =
  let start_date = Lib.Event.start_date ev in
  let end_date = Lib.Event.end_date ev in
  [
    h2 [class_ "text-center"] [txt "%s" (Lib.Event.name ev)];
    (if Lib.Date.equal start_date end_date then
      h6 [class_ "text-end"] [txt "%s" (Display.date start_date)]
    else
      h6
        [class_ "text-end"]
        [txt "%s - %s" (Display.date @@ Lib.Event.start_date ev)
                      (Display.date @@ Lib.Event.end_date ev)])
  ]

let event_infos ev =
  div [class_ "row py-3 border-bottom"] [
    h5 [] [txt "Infos"];
    div [class_ "row"] [
      div [class_ "col"] [
        txt "Name: %s" (Lib.Event.short_name ev);
      ];
      div [class_ "col"] [
       txt "Public: %b" (Lib.Event.public ev);
      ];
      div [class_ "col"] [
        txt "Status: %s" (Display.event_status ev);
      ]
    ]
  ]

let comp_item_status comp =
  match Lib.Competition.status comp with
  | Setup -> "list-group-item-warning"
  | Registration
  | Distribution
  | Progress -> "list-group-item-primary"
  | Finished -> "list-group-item-success"

let admin_comp_list ~comps =
  div [class_ "row py-3 border-bottom"] [
    h5 [] [txt "Competitions"];
    ul [class_ "list-group"] (
      List.map (fun comp ->
        li [class_ "list-group-item %s" (comp_item_status comp)] [
          a
            [path_attr href Paths.Page.comp (Lib.Competition.id comp)]
            [txt "%s" (Display.competition_name comp)];
        ]
      ) comps
    )
  ]

let admin_panel_setup ~ev ~comps =
  [
    (* TODO: add option to create a comp *)
    event_infos ev;
    admin_comp_list ~comps;
    button
      [ class_ "btn btn-success"; path_attr Hx.get Paths.Htmx.event_reg (Lib.Event.id ev);
        Hx.confirm "Ready ?" ]
      [ txt "Start Registration !" ];
  ]

let admin_panel_registration ~ev ~comps =
  [
    event_infos ev;
    admin_comp_list ~comps;
    button
      [ class_ "btn btn-success"; path_attr Hx.get Paths.Htmx.event_start (Lib.Event.id ev);
        Hx.confirm "Ready ?" ]
      [ txt "Start Event !" ];
  ]

let admin_panel_progress ~ev ~comps =
  [
    event_infos ev;
    div [class_ "row border-bottom py-3"] [
      div [class_ "col"] [
        a
          [path_attr href Paths.Page.event_distrib (Lib.Event.id ev)]
          [txt "Bib Distribution";];
      ];
      div [class_ "col"] [
        a
          [path_attr href Paths.Page.event_bibs (Lib.Event.id ev)]
          [txt "Bib List";];
      ];
    ];
    admin_comp_list ~comps;
  ]

let admin_panel_finished ~ev ~comps =
  [
    event_infos ev;
    admin_comp_list ~comps;
  ]

let bibs_panel ~ev =
  match Lib.Event.status ev with
  | Setup -> null []
  | Registration -> null []
  | In_progress ->
    div [class_ "row border-bottom py-3"] [
      div [class_ "col"] [
        a
          [path_attr href Paths.Page.event_distrib (Lib.Event.id ev)]
          [txt "Bib Distribution";];
      ];
    ]
  | Finished -> null []

let admin_panel ~ev ~comps =
  div [class_ "row border border-2 rounded mx-3 my-3 p-2"] (
    h4 [] [txt "Admin panel"] ::
    (match Lib.Event.status ev with
     | Setup -> admin_panel_setup ~ev ~comps
     | Registration -> admin_panel_registration ~ev ~comps
     | In_progress -> admin_panel_progress ~ev ~comps
     | Finished -> admin_panel_finished ~ev ~comps
    )
  )

(* Competitions List *)
(* ************************************************************************* *)

(* Competitions List *)
let competition_panel ~comps =
  div [class_ "container"] [
    div [class_ "accordion"; id "accordionComps"] (
      List.mapi (fun i comp ->
        div [class_"accordion-item"] [
          h4 [class_ "accordion-header"] [
            button [class_ "accordion-button collapsed"; type_ "button";
                    string_attr ~raw:true "data-bs-toggle" "collapse";
                    string_attr ~raw:true "data-bs-target" "#comp-%d" i;
                    Aria.controls "comp%d" i; Aria.expanded false] [
              txt "%s" (Display.competition_name comp)
            ];
          ];
          div [id "comp-%d" i; class_ "accordion-collapse collapse";
               (* string_attr ~raw:true "data-bs-parent" "#accordionComps" *)] [
            div [class_ "accordion-body"] [
              div [path_attr Hx.get Paths.Htmx.comp_view (Lib.Competition.id comp);
                   Hx.swap "outerHTML"; Hx.trigger "revealed";] [
                div [class_ "d-flex justify-content-center"] [
                  div [class_ "spinnner spinner-border"; role `status] [
                    span [class_ "visually-hidden"] [txt "Loading..."]
                  ]
                ]
              ]
            ];
          ];
        ]
      ) comps
    );
  ]


(* Promotions *)
(* ************************************************************************* *)

let promotions l =
    let cmp (_d, p, _comp) (_d', p', _comp') =
      let open CCOrd in
      Lib.Divisions.compare
        (Lib.Divisions.normalize (Lib.Promotion.old_divs p))
        (Lib.Divisions.normalize (Lib.Promotion.old_divs p'))
      <?> (Lib.Divisions.compare,
           Lib.Divisions.normalize @@ Lib.Promotion.new_divs p,
           Lib.Divisions.normalize @@ Lib.Promotion.new_divs p')
      <?> (Lib.Role.compare, Lib.Promotion.role p, Lib.Promotion.role p')
    in
    let eq x y = cmp x y = 0 in
    let promotions =
      l
      |> List.filter (fun (_d, p, _comp) ->
          (Lib.Promotion.old_divs p <> Novice  &&
           Lib.Promotion.old_divs p <> None) ||
          (Lib.Promotion.new_divs p <> Novice &&
           Lib.Promotion.new_divs p <> None))
      |> List.sort cmp
      |> CCList.group_succ ~eq
    in
    div [class_ "row p-3 my-3"] [
      div [class_ "col"] [
        table [class_ "table"] [
          tbody [] (CCList.flat_map (fun l ->
              List.map (fun (dancer, promotion, comp) ->
                  let style =
                    if Lib.Division.equal
                        (Lib.Divisions.highest_div (Lib.Promotion.old_divs promotion))
                        (Lib.Divisions.highest_div (Lib.Promotion.new_divs promotion))
                    then
                      "table-secondary"
                    else
                      "table-light"
                  in
                  tr [class_ "%s" style] [
                    td [] [txt "%s -> %s"
                             (Display.divisions (Lib.Promotion.old_divs promotion))
                             (Display.divisions (Lib.Promotion.new_divs promotion))];
                    td [] [txt "%s"(Display.role (Lib.Promotion.role promotion))];
                    td [] [txt "%s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)];
                    td [] [match Lib.Promotion.reason promotion with
                        | Participation -> txt "Première participation à une compétition"
                        | Invited -> txt "Invitation à une compétition qualifiante"
                        | Qualifying_finalist -> txt "Finaliste d'une compétition qualifiante"
                        | Inter_finalist -> txt "Finaliste en Inter (cf période de transition)"
                        | Points_soft -> txt "Points (seuil doux)"
                        | Points_hard -> txt "Points (seuil dur)"
                        | Points_auto -> txt "Points (auto)"
                        | Reform -> txt "Réforme"
                      ];
                    td [] [match comp with
                        | None -> null []
                        | Some comp -> txt "%s" (Display.competition_name comp)
                      ];
                  ]
                ) l
            ) promotions
            )
        ]
      ]
    ]

let promotion_panel = function
  | None -> null []
  | Some l -> promotions l

(*
  | _ ->
    if User.check_perms ~req ~st [Edit_event{ev}] then begin
      div [class_ "row m-3 py-3"] [
        div [class_ "row"] [
          a [path_attr href Paths.Page.event_promotions (Lib.Event.id ev)] [txt "promotions !!"]
        ]
      ]
    end else null []
*)

(* ADMIN endpoints *)
(* ************************************************************************* *)

(* Htmx endoint: start an event's registration phase *)
let admin_event_reg : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.event_reg
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st ev_id ->
        render @@
        let* ev = Api.Event.get ~st ev_id in
        let* comp_ids = Api.Event.competitions ~st ev in
        let* comps = Result.List.all @@ List.map (Api.Competition.get ~st ?user ~ev) comp_ids in
        (* TODO: assert the status before switching them ? *)
        let ev = Lib.Event.with_status Registration ev in
        let comps = List.map (Lib.Competition.with_status Registration) comps in
        let* () = Api.Event.update ~st ?user ev in
        let* () = Result.List.iter (Api.Competition.update ~st ?user) comps in
        ok @@ `Refresh (Lwt.return ()))

(* Htmx endpoint: start an event IRL *)
let admin_event_start : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.event_start
    ~render:(fun () -> [])
    ~query:(fun ~render ?user _req st id ->
        render @@
        let* ev = Api.Event.get ~st id in
        (* TODO: assert the status before switching them ? *)
        let ev = Lib.Event.with_status In_progress ev in
        let* () = Api.Event.update ~st ?user ev in
        ok @@ `Refresh (Lwt.return ()))


(* Pages *)
(* ************************************************************************* *)

let page : Endpoint.t =
  Endpoint.get ()
    ~path:Paths.Page.event ~root:(Event [])
    ~render:(fun (perms, ev, comps, promotions) ->
        titles ~ev @ [
          (match perms with
           | `Admin -> admin_panel ~ev ~comps
           | `Bibs -> bibs_panel ~ev
           | `Other -> null []);
          competition_panel ~comps;
          promotion_panel promotions;
        ])
    ~query:(fun ~render ?user _req st id ->
        render @@
        (* Fetch event *)
        let* ev = Api.Event.get ~st ?user id in
        let* comp_ids = Api.Event.competitions ~st ?user ev in
        (* We need to look at permissions to decide what to show *)
        let perms =
          if Api.Permission.check ~st ?user (Edit_event { ev }) then `Admin
          else if Api.Permission.check ~st ?user (Bibs_modify { ev }) then `Bibs
          else `Other
        in
        (* Get comps, and filter out the ones the user does not have permission to see
           but only if the user does not have edit rights. If the suer has edit rights
           on the event, he/she should have access to all comps. *)
        let* comps =
          List.map (Api.Competition.get ~st ?user ~ev) comp_ids
          |> match perms with `Admin -> Result.List.all | _ -> Api.Permission.all_allowed
        in
        (* Fetch promotions if the event is finished *)
        let* promotions =
          match Lib.Event.status ev with
          | Finished ->
            let* l = Api.Event.promotions ~st ?user ev in
            let* l =
              l
              |> List.map (fun promotion ->
                  let* dancer = Api.Dancer.get ~st ?user (Lib.Promotion.dancer promotion) in
                  let* comp =
                    match Lib.Promotion.comp promotion with
                    | None -> ok None
                    | Some comp ->
                      let* comp = Api.Competition.get ~st ?user comp in
                      ok (Some comp)
                  in
                  ok (dancer, promotion, comp))
              |>
              Result.List.all
            in
            ok @@ Some l
          | _ -> ok None
        in
        ok (Endpoint.Page { title = "Event"; body = (perms, ev, comps, promotions); })
      )

(*
(* TODO: uncomment this code and restor the promotions page (maybe move it to a separate file ? *)
let promotions_page req ev_id =
  let$ st = State.get req in
  let ev = Db.Event.get ~st ev_id in
  let$ () = Page.mk' ~req ~st ~root:(Event [Event{ev}]) ~title:"Event" ~perms:[Edit_event{ev}] in
  let comps = Db.Event.competitions ~st ev in
  let l = CCList.flat_map (fun comp -> Db.Results.promotions_for_comp ~st ~event:ev ~comp) comps in
  titles ~req ~st ~ev @ [
      display_promotions ~req ~st l;
  ]
*)

