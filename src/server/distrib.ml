
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Html
open! Syntax

(* Display functions *)
(* ************************************************************************* *)

let search_bar ~csrf_tag ~ev =
  div [class_"row"] [
    div [class_ "row"] [
      div [class_ "col"] [h2 [] [txt "Bib Distribution"]];
      div [class_ "col"] [div [id "search-spinner"; class_ "col spinner-border htmx-indicator"] []];
    ];
    form [] [
      csrf_tag;
      input [
        class_ "form-control"; type_ "search"; name "search"; placeholder "search a dancer"; autocomplete `off;
        path_attr Hx.post Paths.Post.event_distrib (Lib.Event.id ev);
        Hx.trigger "input changed delay:300ms, keyup[key=='Enter'], load";
        Hx.target "#search-results"; Hx.indicator "#search-spinner";
      ];
    ];
    div [class_ "row"] [
      div [class_ "col container"; id "search-results"] [
      ]
    ]
  ]

let distrib_cell ~csrf_tag ~comp ~dancer ~role ~bib:bib_opt prev =
  let can_compete =
    let dancer_divs = lazy (
      match (role : Lib.Role.t) with
      | Leader -> Lib.Dancer.as_leader dancer
      | Follower -> Lib.Dancer.as_follower dancer
      | Switch -> assert false (* TODO: fix this *)
    )
    in
    match Lib.Competition.kind comp, Lib.Competition.category comp with
    | Jack_and_Jill, Competitive div -> Lib.Divisions.includes div (Lazy.force dancer_divs)
    | High_low { high; }, _ ->
      if Lib.Role.equal role high then
        Lib.Divisions.includes Intermediate (Lazy.force dancer_divs) ||
        Lib.Divisions.includes Advanced (Lazy.force dancer_divs)
      else
        Lib.Divisions.includes Novice (Lazy.force dancer_divs)
    | _ -> true
  in
  if can_compete then
    let sid =
      Format.asprintf "dancer-%d-%d-%d"
        (Lib.Dancer.id dancer)
        (Lib.Competition.id comp)
        (Db.Role.to_int role)
    in
    let spinner_id =
      Format.asprintf "spinner-%d-%d-%d"
        (Lib.Dancer.id dancer)
        (Lib.Competition.id comp)
        (Db.Role.to_int role)
    in
    form
      [ path_attr Hx.post (match bib_opt with None -> Paths.Htmx.distrib_add | Some _ -> Paths.Htmx.distrib_delete);
        Hx.target "this"; Hx.swap "outerHTML"; Hx.indicator "#%s" spinner_id;
        (match bib_opt with None -> null_ | Some bib -> Hx.confirm "Are you sure you want to delete bib #%d ?" bib); ]
      [
        csrf_tag;
        input [type_ "hidden"; name "comp"; value "%d" (Lib.Competition.id comp)];
        input [type_ "hidden"; name "dancer"; value "%d" (Lib.Dancer.id dancer)];
        input [type_ "hidden"; name "role"; value "%s" (match (role : Lib.Role.t) with Leader -> "Leader" | Follower -> "Follower" | Switch -> "Switch")];
        div [class_ "input-group mb-1 %s" (match prev with `Neutral -> "" | `Bad _ | `Good -> "has-validation")] [
          span [class_ "input-group-text"; id "%s" sid] [txt "#"];
          input [ type_ "text"; name "bib"; Aria.describedby "%s" sid;
                  class_ "form-control %s" (match prev with `Neutral -> "" | `Bad _ -> "is-invalid" |`Good -> "is-valid");
                  (match bib_opt with None -> null_ | Some _ -> readonly);
                  (match bib_opt with None -> (match prev with `Neutral | `Good -> null_ | `Bad (bib, _) -> value "%d" bib) | Some bib -> value "%d" bib)];
          button
            [ class_ "btn %s" (match bib_opt with None -> "btn-outline-primary" | Some _ -> "btn-outline-danger"); type_ "submit"; ]
            [ 
              span [id "%s" spinner_id; class_ "mx-1 spinner-border spinner-border-sm htmx-indicator"] [];
              txt "%s" (match bib_opt with None -> "save" | Some _ -> "delete");
            ];
            (match prev with
              | `Neutral | `Good -> null []
              | `Bad (_, msg) -> div [class_ "invalid-feedback"] [txt "%s" msg]
            );
      ];
    ]
  else
    div
      [class_ "mb-1 text-center text-body-tertiary"]
      [i [class_ "bi bi-slash-circle-fill"] []]

let distrib_row ~csrf_tag (dancer, comps) =
  div [class_ "row border border-2 border-black rounded px-2 py-2 my-4 align-items-center"] [
    div [class_ "col"] (
      div [class_ "row py-2"] [
        div [class_ "col text-start"] [txt "Leader: %s" (Display.divisions (Lib.Dancer.as_leader dancer))];
        div [class_ "col text-center"] [txt "%s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)];
        div [class_ "col text-end"] [txt "Follower: %s" (Display.divisions (Lib.Dancer.as_follower dancer))];
      ] :: List.map (function
          | `Triple_threat (comp) ->
            div [class_"row py-2 border-1 border-top"] [
              div [class_ "col text-start"] [txt "..."];
              div [class_ "col text-center"] [txt "%s" (Display.competition_name comp)];
              div [class_ "col text-end"] [txt "..."]
            ]
          | `Switch (comp, bib) ->
            div [class_"row py-2 border-1 border-top"] [
              div [class_ "col text-start"] [distrib_cell ~csrf_tag ~comp ~dancer ~role:Switch ~bib `Neutral];
              div [class_ "col text-center"] [txt "%s" (Display.competition_name comp)];
              div [class_ "col text-end"] [txt "..."]
               ]
          | `Regular (comp, bib_leader, bib_follow) ->
            div [class_"row py-2 border-1 border-top"] [
              div [class_ "col text-start"] [distrib_cell ~csrf_tag ~comp ~dancer ~role:Leader ~bib:bib_leader `Neutral];
              div [class_ "col text-center"] [txt "%s" (Display.competition_name comp)];
              div [class_ "col text-end"] [distrib_cell ~csrf_tag ~comp ~dancer ~role:Follower ~bib:bib_follow `Neutral];
            ]
        ) comps
    );
  ]

let distrib_dancer_add ~csrf_tag ~ev ~first_name ~last_name =
  div [class_ "row border border-2 border-black rounded px-2 py-2 my-4 align-items-center"; id "foobar"] [
    div [class_ "col"] [
      div [class_ "row py-2"] [
        form [ class_ "row";
          path_attr Hx.post Paths.Htmx.distrib_dancer_add (Lib.Event.id ev);
          Hx.target "#foobar"; Hx.swap "outerHTML";
        ] [
          csrf_tag;
          div [class_ "col py-1"] [span [class_ "align-middle"] [txt "First Name:"]];
          div [class_ "col"] [
            input [ class_ "form-control"; type_ "text"; name "first_name";
                    placeholder "First Name"; value "%s" first_name];
          ];
          div [class_ "col py-1"] [span [class_ "align-middle"] [txt "Last Name:"]];
          div [class_ "col"] [
            input [ class_ "form-control"; type_ "text"; name "last_name";
                    placeholder "Last Name"; value "%s" last_name];
          ];
          div [class_ "col"] [
            button [class_ "btn btn-primary"] [txt "Create Dancer"];
          ]
        ]
      ]
    ]
  ]

let distrib_row_attendee ~csrf_tag ~ev attendee =
  distrib_dancer_add ~csrf_tag ~ev
    ~first_name:(Lib.Attendee.first_name attendee)
    ~last_name:(Lib.Attendee.last_name attendee)


(* Page & Search API *)
(* ************************************************************************* *)

let page : Endpoint.t =
  Endpoint.get ()
    ~path:Paths.Page.event_distrib ~root:(Event [])
    ~render:(fun (csrf_tag, ev) -> [search_bar ~csrf_tag ~ev])
    ~query:(fun ~render ?user req st id ->
        render @@
        let* ev = Api.Event.get ~st ?user id in
        let csrf_tag = csrf_tag req in
        ok (Endpoint.Page { title = "Bibs"; body = (csrf_tag, ev); }))

let search_api : Endpoint.t =
  let form =
    let open Form in
    let+ pattern = required string "search" in
    pattern
  in
  Endpoint.htmx_post ()
    ~path:Paths.Post.event_distrib
    ~render:(function
        | `Too_short ->
          [ div [class_ "row"] [
                p [class_ "text-center py-5"] [txt "type at least 2 letters to search..."] ] ]
        | `Add (csrf_tag, ev, first_name, last_name) ->
          [distrib_dancer_add ~csrf_tag ~ev ~first_name ~last_name]
        | `Results (csrf_tag, ev, dancers, attendees) ->
          (List.map (distrib_row ~csrf_tag) dancers) @
          [div [class_ "row border my-3 mx-3"] []] @
          (List.map (distrib_row_attendee ~csrf_tag ~ev) attendees)
      )
    ~query:(fun ~render ?user req st id ->
        let%lwt form_result = Endpoint.form_parse ~form req in
        render @@
        let* pattern = form_result in
        let* ev = Api.Event.get ~st ?user id in
        if String.length pattern < 2 then
          ok @@ `Body `Too_short
        else begin
          let* comp_ids = Api.Event.competitions ~st ?user ev in
          let comps_ress = List.map (Api.Competition.get ~st ?user) comp_ids in
          let* comps = Result.List.all comps_ress in
          let comps = List.filter (fun comp -> Lib.Competition.status comp = Distribution) comps in
          let* dancers = Api.Dancer.fuzzy_search ~st ?user pattern in
          let* attendees = Api.Attendees.fuzzy_search ~st ?user ev pattern in
          match dancers, attendees with
          | [], [] ->
            let first_name, last_name =
              match String.split_on_char ' ' pattern with
              | [first_name; last_name] -> first_name, last_name
              | [name] -> name, name
              | _ -> "", ""
            in
            ok @@ `Body (`Add (csrf_tag req, ev, first_name, last_name))
          | _ ->
            let* dancers =
              List.map (fun dancer ->
                  let* comp_bibs =
                    List.map (fun comp ->
                        match Lib.Competition.kind comp with
                        | Triple_threat -> ok @@ `Triple_threat comp
                        | Switch_JJ ->
                          let* bib = Api.Bib.find ~st ?user ~comp (Any (Single { target = dancer; role = Switch })) in
                          ok @@ (`Switch (comp, bib))
                        | _ ->
                          let* leader_bib = Api.Bib.find ~st ?user ~comp (Any (Single { target = dancer; role = Leader })) in
                          let* follow_bib = Api.Bib.find ~st ?user ~comp (Any (Single { target = dancer; role = Follower })) in
                          ok @@ (`Regular (comp, leader_bib, follow_bib))
                      ) comps
                    |> Result.List.all
                  in
                  ok @@ (dancer, comp_bibs)
                ) dancers
              |> Result.List.all
            in
            ok @@ `Body (`Results (csrf_tag req, ev, dancers, attendees))
        end
      )

(* Adding/modifying Bibs *)
(* ************************************************************************* *)

let decode_role = function
    | "Leader" -> Ok Lib.Role.Leader
    | "Follower" -> Ok Lib.Role.Follower
    | _ -> Error "bad role"

let modify_form =
  let open Form in
  let+ comp = required int "comp"
  and+ dancer = required int "dancer"
  and+ role = required decode_role "role"
  and+ bib = required int "bib"
  in
  comp, dancer, role, bib

let add : Endpoint.t =
  Endpoint.htmx_post ()
    ~path:Paths.Htmx.distrib_add
    ~render:(fun (csrf_tag, comp, dancer, role, bib, status) ->
        [distrib_cell ~csrf_tag ~comp ~dancer ~role ~bib status]
      )
    ~query:(fun ~render ?user req st ->
        let%lwt form_result = Endpoint.form_parse ~form:modify_form req in
        render @@
        let* (comp_id, dancer_id, role, bib) = form_result in
        let* comp = Api.Competition.get ~st ?user comp_id in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* dancer = Api.Dancer.get ~st ?user dancer_id in
        let* prev_bib = Api.Bib.get ~st ?user ~comp ~ev bib in
        begin match prev_bib with
        | None ->
          let target = Lib.Target.(Any (Single { target = dancer_id; role; })) in
          let* () = Api.Bib.add ~st ?user ~ev ~comp target bib in
          ok @@ `Body (csrf_tag req, comp, dancer, role, Some bib, `Good)
        | Some _target ->
          ok @@ `Body (csrf_tag req, comp, dancer, role, Some bib,  `Bad (bib, "bib already taken !"))
        end
      )

let delete : Endpoint.t =
  Endpoint.htmx_post ()
    ~path:Paths.Htmx.distrib_delete
    ~render:(fun (csrf_tag, comp, dancer, role, bib, status) ->
        [distrib_cell ~csrf_tag ~comp ~dancer ~role ~bib status]
      )
    ~query:(fun ~render ?user req st ->
        let%lwt form_result = Endpoint.form_parse ~form:modify_form req in
        render @@
        let* (comp_id, dancer_id, role, bib) = form_result in
        let* comp = Api.Competition.get ~st ?user comp_id in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* dancer = Api.Dancer.get ~st ?user dancer_id in
        let* () = Api.Bib.delete ~st ~ev ~comp bib in
        ok @@ `Body (csrf_tag req, comp, dancer, role, None, `Neutral)
      )

let add_dancer : Endpoint.t =
  let form =
    let open Form in
    let+ first_name = required string "first_name"
    and+ last_name = required string "last_name"
    in
    first_name, last_name
  in
  Endpoint.htmx_post ()
    ~path:Paths.Htmx.distrib_dancer_add
    ~render:(fun (csrf_tag, dancer) ->
        [distrib_row ~csrf_tag dancer]
      )
    ~query:(fun ~render ?user req st id ->
        let%lwt form_result = Endpoint.form_parse ~form req in
        render @@
        let* (first_name, last_name) = form_result in
        let* ev = Api.Event.get ~st ?user id in
        (* TODO: factor this code wisht the same one in [search_api] *)
        let* comp_ids = Api.Event.competitions ~st ?user ev in
        let comps_ress = List.map (Api.Competition.get ~st ?user) comp_ids in
        let* comps = Result.List.all comps_ress in
        let comps = List.filter (fun comp -> Lib.Competition.status comp = Distribution) comps in
        let* dancer = Api.Dancer.add () ~st ~first_name ~last_name ~as_leader:None ~as_follower:None in
        let* comp_bibs =
          List.map (fun comp ->
              match Lib.Competition.kind comp with
              | Triple_threat -> ok @@ `Triple_threat comp
              | Switch_JJ ->
                let* bib = Api.Bib.find ~st ?user ~comp (Any (Single { target = dancer; role = Switch })) in
                ok @@ (`Switch (comp, bib))
              | _ ->
                let* leader_bib = Api.Bib.find ~st ~comp (Any (Single { target = dancer; role = Leader })) in
                let* follow_bib = Api.Bib.find ~st ~comp (Any (Single { target = dancer; role = Follower })) in
                ok @@ (`Regular (comp, leader_bib, follow_bib))
            ) comps
          |> Result.List.all
        in
        ok @@ `Body (csrf_tag req, (dancer, comp_bibs))
      )

