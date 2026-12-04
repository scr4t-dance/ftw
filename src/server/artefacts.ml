
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax
open! Dream_html
open! Dream_html.HTML

module M = Lib.Ranking.Matrix


(* Helpers *)
(* ************************************************************************* *)

let flmap f l =
  let rec aux acc status = function
  | [] -> List.rev acc
  | [x] ->
    begin match status with
      | `Start -> aux (List.rev_append (f `Only x) acc) `End []
      | _ -> aux (List.rev_append (f `End x) acc) `End []
    end
  | x :: r -> aux (List.rev_append (f status x) acc) `Middle r
in
aux [] `Start l

let flmap2 f l l' =
  let rec aux acc status l l' =
  match l, l' with
  | [], [] -> List.rev acc
  | [x], [y] ->
    begin match status with
     | `Start -> aux (List.rev_append (f `Only x y) acc) `End [] []
     | _ -> aux (List.rev_append (f `End x y) acc) `End [] []
  end
  | x :: r, y :: r' -> aux (List.rev_append (f status x y) acc) `Middle r r'
  | _ -> assert false
in
aux [] `Start l l'


(* Overall view *)
(* ************************************************************************* *)

let yan_weighted_headers ~phase ~judges ~judge_criterions ~head_criterions =
  thead [] [
      tr [] ([ 
        th [] [];
        th [] [];
        th [] [];
        th [] [];
        ] @ (List.map (fun (dancer, head) ->
        th
          [colspan (if head then List.length head_criterions else List.length judge_criterions);
           class_ "text-center border-start border-end border-dark"]
          [a
            [class_ "btn btn-secondary"; path_attr href Paths.Page.judge_artefacts (Lib.Phase.id phase) (Lib.Dancer.id dancer)]
            [txt "%s%s" (Lib.Dancer.first_name dancer) (if head then "*" else "")]
          ]
        ) judges)
      );
      tr [] ([ 
        th [scope "col"] [txt "Rank"];
        th [scope "col"] [txt "#"];
        th [scope "col"] [txt "Dancer"];
        th [scope "col"] [txt "Score"];
        ] @ (flmap (fun _ (_dancer, head) ->
                flmap (fun pos criterion ->
                  let borders =
                    match pos with 
                    | `Start -> "border-start"
                    | `Middle -> ""
                    | `End -> "border-end"
                    | `Only -> "border-start border-end"
                  in
                  [th [scope "col"; class_ "border-dark %s" borders] [txt "%s" criterion]]
                ) (if head then head_criterions else judge_criterions)
              ) judges)
      )]

let yan_weighted_row
    ~judge_criterions ~judge_weights ~head_criterions ~head_weights
    ~dancer_map ~bib_map ~target_map
    ~matrix ~i
  =
  let target = Lib.Id.Map.find (M.target matrix ~i) target_map in
  let target' =
    Lib.Target.map_any target
      ~f:(fun id -> Lib.Id.Map.find id dancer_map)
  in
  let ranked = (M.ranks matrix).ranks.(i) in
  tr [] (
    (* Rank *)
    td [] [match (ranked : _ Lib.Ranking.One.ranked) with
      | None -> txt ""
      | Ranked { rank; target = _; } ->
        txt "%s" (Display.rank rank)
      | Tie { rank; tie = _; } ->
        if (Lib.Rank.equal rank (Lib.Rank.of_index i)) then
          txt "%s" (Display.rank rank)
        else
          txt ""
    ] ::
    (* Bib *)
    td [] [
      match Db.Bib.TMap.find target bib_map with
      | exception Not_found ->
        begin match target with
        | Any Couple { leader; follower; } ->
          begin match
            Db.Bib.TMap.find (Any (Single { target = leader; role = Leader; })) bib_map,
            Db.Bib.TMap.find (Any (Single { target = follower; role = Follower; })) bib_map
           with
            | lbib, fbib ->
              txt "#%d / #%d" lbib fbib
            | exception Not_found -> txt "?"
          end
        | _ -> txt "?"
        end
      | bib -> txt "#%d" bib
    ] ::
    (* Dancer/target *)
    td [] [txt "%s" (Display.target target')] ::
    (* Total score *)
    td [] [
      let Lib.Ranking.Yan_weighted.{ judges; head; bonus } = M.get ~i matrix in
      if bonus = 0 then
        txt "%d / %d" judges head
      else
        txt "%d / %d.%d" judges head bonus
    ] ::
    (* Individual judges notes *)
    (List.flatten @@ List.init (M.width matrix) (fun j ->
      let head = M.is_head matrix ~j in
      let weights = if head then head_weights else judge_weights in
      match M.artefact matrix ~i ~j with
      | Some Yans l ->
        flmap2 (fun pos yan weights ->
          let borders =
            match pos with 
            | `Start -> "border-start"
            | `Middle -> ""
            | `End -> "border-end"
            | `Only -> "border-start border-end"
          in
          let color =
            match (yan : Lib.Artefact.yan) with
            | Yes -> "table-success"
            | Alt -> "table-warning"
            | No -> "table-danger"
          in
          let score =
            match (yan : Lib.Artefact.yan) with
            | Yes -> weights.Lib.Ranking.Yan_weighted.yes
            | Alt -> weights.Lib.Ranking.Yan_weighted.alt
            | No -> weights.Lib.Ranking.Yan_weighted.no
          in
          [
            td [class_ "text-center border-dark %s %s" color borders]
              [txt "%d" score]
          ]
          ) l weights
      | _ ->
        let head = M.is_head matrix ~j in
        let criterions = if head then head_criterions else judge_criterions in
        List.map (fun _ ->
          td [class_ "table-dark"] []
          ) criterions
    ))
  )

let yan_weighted_infos ~phase
    ~judge_criterions ~judge_weights ~head_criterions ~head_weights
    ~dancer_map ~bib_map ~target_map
    ~matrix
  =
  let judges =
    List.init (M.width matrix) (fun j ->
      let head = M.is_head matrix ~j in
      let judge_id = M.judge matrix ~j in
      let dancer = Lib.Id.Map.find judge_id dancer_map in
      dancer, head
    )
  in
  table [class_ "table table-hover my-2 py-3"] [
    yan_weighted_headers ~phase ~judges ~judge_criterions ~head_criterions;
    tbody [] (List.init (M.length matrix) (fun i ->
        yan_weighted_row
          ~judge_criterions ~judge_weights ~head_criterions ~head_weights
          ~dancer_map ~bib_map ~target_map
          ~matrix ~i
      ))
  ]

let rpss_headers ~judges ~phase ~n =
  thead [] [
    tr [] [
      th [] [];
      th [colspan 2; class_ "text-center border-end"] [txt "Couple"];
      th [colspan (List.length judges)] [txt "Judges Rankings"];
      th [colspan n] [txt "Relative Placements"]; 
    ];
    tr [] (
      th [] [txt "Rank"] ::
      th [] [txt "Bibs"] ::
      th [] [txt "Target"] ::
      (List.map (fun (judge, head) ->
        td [] [
          a
            [class_ "btn btn-secondary"; path_attr href Paths.Page.judge_artefacts (Lib.Phase.id phase) (Lib.Dancer.id judge)]
            [txt "%s%s" (Lib.Dancer.first_name judge) (if head then "*" else "")];
        ]) judges)
      @ (List.init n (fun i ->
        th [] [txt "1-%d" (i + 1)]
        ))
    )
  ]

let rpss_row ~dancer_map ~bib_map ~target_map ~matrix ~i =
  let target = Lib.Id.Map.find (M.target matrix ~i) target_map in
  let target' = Lib.Target.map_any target ~f:(fun id -> Lib.Id.Map.find id dancer_map) in
  let ranked = (M.ranks matrix).ranks.(i) in
  let cells : Lib.Ranking.RPSS.acc = M.get matrix ~i in
  tr [] (
    (* Rank *)
    td [] [match (ranked : _ Lib.Ranking.One.ranked) with
      | None -> txt ""
      | Ranked { rank; target = _; } ->
        txt "%s" (Display.rank rank)
      | Tie { rank; tie = _; } ->
        if (Lib.Rank.equal rank (Lib.Rank.of_index i)) then
          txt "%s" (Display.rank rank)
        else
          txt ""
    ] ::
    (* Bibs *)
    td [] [
      try txt "#%d" (Db.Bib.TMap.find target bib_map)
      with Not_found ->
      match target with
      | Any Single _ -> txt "??"
      | Any Couple { leader; follower; } ->
        begin try
          txt "#%d - #%d"
            (Db.Bib.TMap.find (Any (Single { target = leader; role = Leader; })) bib_map)
            (Db.Bib.TMap.find (Any (Single { target = follower; role = Follower; })) bib_map)
          with Not_found ->
            begin try
                txt "#%d - #%d"
                  (Db.Bib.TMap.find (Any (Single { target = leader; role = Switch; })) bib_map)
                  (Db.Bib.TMap.find (Any (Single { target = follower; role = Switch; })) bib_map)
              with Not_found ->
                txt "??"
            end
        end
      | Any Trouple { target1; target2; target3; } ->
        begin try
          txt "#%d - #%d - #%d"
            (Db.Bib.TMap.find (Any (Single { target = target1; role = Switch; })) bib_map)
            (Db.Bib.TMap.find (Any (Single { target = target2; role = Switch; })) bib_map)
            (Db.Bib.TMap.find (Any (Single { target = target3; role = Switch; })) bib_map)
          with Not_found ->
            txt "??"
        end
    ] ::
    (* Target *)
    td [] [txt "%s" (Display.target target') ] ::
    (List.init (M.width matrix) (fun j ->
      match M.artefact matrix ~i ~j with
      | Some Rank r -> td [] [txt "%d" (Lib.Rank.rank r)]
      | _ -> td [class_ "table-dark"] []
    )) @
    (List.init (M.length matrix) (fun k ->
      let cell = cells.(k) in
      match cell.votes, cell.sum, cell.head with
      | None, _, _ -> td [] [txt "--"]
      | Some 0, _, _ -> td [] []
      | Some v, None, None -> td [] [txt "%d" v]
      | Some v, Some s, None -> td [] [txt "%d (%d)" v s]
      | Some v, Some s, Some _ -> td [] [txt "%d (%d)*" v s]
      | _ -> td [class_ "table-danger"] [txt "??"]
      ))
  )

let rpss_info
    ~dancer_map ~bib_map ~target_map
    ~phase ~matrix
  =
  let n = M.length matrix in
  let judges =
    List.init (M.width matrix) (fun j ->
      let head = M.is_head matrix ~j in
      let judge_id = M.judge matrix ~j in
      let dancer = Lib.Id.Map.find judge_id dancer_map in
      dancer, head
    )
  in
  table [class_ "table"] [
    rpss_headers ~judges ~phase ~n;
    tbody [] (List.init (M.length matrix) (fun i ->
      rpss_row ~dancer_map ~bib_map ~target_map ~matrix ~i
      ));
  ]

let with_info
    ~dancer_map ~bib_map ~target_map
    ~phase ranking
  =
  match Lib.Ranking.Res.info ranking with
  | RPSS matrix ->
    rpss_info ~dancer_map ~bib_map ~target_map ~phase ~matrix
  | Yan_weighted matrix ->
    let judge_criterions =
      match Lib.Phase.judge_artefact_descr phase with
      | Yans { criterions } -> criterions
      | _ -> assert false
    in
    let head_criterions =
      match Lib.Phase.head_judge_artefact_descr phase with
      | Yans { criterions } -> criterions
      | _ -> assert false
    in
    let judge_weights, head_weights =
      match Lib.Phase.ranking_algorithm phase with
      | Yan_weighted { weights; head_weights; } -> weights, head_weights
      | _ -> assert false
  in
  yan_weighted_infos
    ~judge_criterions ~judge_weights ~head_criterions ~head_weights
    ~dancer_map ~bib_map ~target_map
    ~phase ~matrix

let ranking_view
    ~dancer_map ~bib_map ~target_map
    ~phase ranking =
  let l =
    match (ranking : _ Lib.Phase.any_ranking) with
    | Any Switchs { switchs; } ->
      [with_info ~dancer_map ~bib_map ~target_map ~phase switchs]
    | Any Singles { leaders; follows; } ->
      [div [class_ "row"] [
          div [class_ "col py-2"] [with_info ~dancer_map ~bib_map ~target_map ~phase leaders];
          div [class_ "col py-2"] [with_info ~dancer_map ~bib_map ~target_map ~phase follows];
        ]
      ]
    | Any Couples { couples } ->
      [with_info ~dancer_map ~bib_map ~target_map ~phase couples]
    | Any Trouples { trouples } ->
      [with_info ~dancer_map ~bib_map ~target_map ~phase trouples]
  in
  div [class_ "row"] l

let htmx_view : Endpoint.t =
  Endpoint.htmx_get ()
    ~path:Paths.Htmx.artefacts_view
    ~render:(fun (dancer_map, bib_map, target_map, phase, ranking) ->
        [ranking_view ~dancer_map ~bib_map ~target_map ~phase ranking]
      )
    ~query:(fun ~render ?user _req st phase_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* dancer_map = Api.Dancer.map ~st ?user () in
        let* bib_map = Api.Bib.get_map ~st ?user ~ev comp in
        let* target_map = Api.Heat.get_map ~st ?user ~ev ~comp phase in
        let ranking = Api.Phase.Ranking.compute ~st:(Api.State.db st) ~comp ~phase in
        ok @@ `Body (dancer_map, bib_map, target_map, phase, ranking)
      )


(* Individual judge view *)
(* ************************************************************************* *)

type yan_count = {
  mutable yes : int;
  mutable alt : int;
  mutable no : int;
}

type counter =
  | Yans of (string * yan_count) list
  | Other

let counter ~judging ~phase =
  let artefact_descr =
    match (judging : Lib.Judging.t) with
    | Head _ -> Lib.Phase.head_judge_artefact_descr phase
    | _ -> Lib.Phase.judge_artefact_descr phase
  in
  match (artefact_descr: Lib.Artefact.Descr.t) with
  | Ranking -> Other
  | Yans { criterions } ->
    Yans (List.map (fun criterion -> criterion, { yes = 0; alt = 0; no = 0 }) criterions)

let col_headers ~judging ~phase =
  let artefact_descr =
    match (judging : Lib.Judging.t) with
    | Head _ -> Lib.Phase.head_judge_artefact_descr phase
    | _ -> Lib.Phase.judge_artefact_descr phase
  in
  match artefact_descr with
  | Ranking -> [td [] [txt "ranking"]]
  | Yans { criterions } -> List.map (fun criterion -> td [] [txt "%s" criterion]) criterions

let input_rank ~target_id ~rank =
  input [
    class_ "form-control"; type_ "number"; min "1"; name "%d" target_id;
    (match rank with
    | None -> placeholder "rank"
    | Some r -> value "%d" (Lib.Rank.rank r))
  ]

let input_yan_num ~counter ~style ~target_id ~criterion ~yan =
  begin match counter, yan with
    | Yans l, Some Lib.Artefact.Yes ->
      let c = List.assoc criterion l in
      c.yes <- c.yes + 1
    | Yans l, Some Lib.Artefact.Alt ->
      let c = List.assoc criterion l in
      c.alt <- c.alt + 1
    | Yans l, Some Lib.Artefact.No ->
      let c = List.assoc criterion l in
      c.no <- c.no + 1
    | _ -> ()
  end;
  match style with
  | `Radio ->
    div [class_ "btn-group d-block"; role `group ] [
      input [ type_ "radio"; class_ "btn-check"; value "1";
              name "%d-%s" target_id criterion;
              id "%d-%s-no" target_id criterion;
              (match yan with None | Some Lib.Artefact.No -> checked | _ -> null_) ];
      label
        [class_ "btn btn-outline-danger"; for_ "%d-%s-no" target_id criterion]
        [txt "No"];
      input [ type_ "radio"; class_ "btn-check"; value "2";
              name "%d-%s" target_id criterion;
              id "%d-%s-alt" target_id criterion;
              (match yan with Some Lib.Artefact.Alt -> checked | _ -> null_)];
      label
        [class_ "btn btn-outline-warning"; for_ "%d-%s-alt" target_id criterion]
        [txt "Alt"];
      input [ type_ "radio"; class_ "btn-check"; value "3";
              name "%d-%s" target_id criterion;
              id "%d-%s-yes" target_id criterion;
              (match yan with Some Lib.Artefact.Yes -> checked | _ -> null_)];
      label
        [class_ "btn btn-outline-success"; for_ "%d-%s-yes" target_id criterion]
        [txt "Yes"];
    ]
  | `Nums ->
    input [
      type_ "number"; class_ "form-control";
      min "1"; max "3"; step "1";
      name "%d-%s" target_id criterion;
      (match yan with
      | None -> null_
      | Some Lib.Artefact.Yes -> value "3"
      | Some Lib.Artefact.Alt -> value "2"
      | Some Lib.Artefact.No -> value "1"
      )
    ]

let cols ~style ~counter ~phase ~judge ~judging ~target_id ~artefact_map =
  let descr =
    match (judging : Lib.Judging.t) with
    | Head _ -> Lib.Phase.head_judge_artefact_descr phase
    | _ -> Lib.Phase.judge_artefact_descr phase
  in
  let artefact : Lib.Artefact.t option =
    match Lib.Id.Map.find (Lib.Dancer.id judge) artefact_map with
    | exception Not_found -> None
    | map -> Lib.Id.Map.find_opt target_id map
  in
  match descr with
  | Ranking ->
    let rank =
      match artefact with
      | Some Rank r -> Some r
      | _ -> None
    in
    [td [] [input_rank ~target_id ~rank]]
  | Yans { criterions } ->
    let l =
      match artefact with
      | Some Yans l -> List.map (fun yan -> Some yan) l
      | _ -> List.map (fun _ -> None) criterions
    in
    List.map2 (fun criterion yan ->
      td
        []
        [ input_yan_num ~counter ~style ~target_id ~criterion ~yan ]
    ) criterions l

let heat_table_singles ~dancer_map ~bib_map ~role ~passages ~col_headers ~cols targets =
  let dancers =
    List.map (fun target_with_id ->
      let target_id = Lib.Target.With_id.id target_with_id in
      let target = Lib.Target.With_id.target target_with_id in
      let Lib.Target.Single { target = dancer_id; role = _; } = target in
      let dancer = Lib.Id.Map.find dancer_id dancer_map in
      let bib_opt = Db.Bib.TMap.find_opt (Lib.Target.Any target) bib_map in
      let passage : Lib.Heat.passage_kind =
        try Lib.Id.Map.find dancer_id passages
        with Not_found -> Only
      in
      target_id, bib_opt, passage, dancer
    ) targets
    |> List.sort (fun (_, b, _, _) (_, b', _, _) -> CCOrd.option Lib.Id.compare b b')
  in
  div [class_ "col"] [
    h5 [] [txt "%s" (match (role : Lib.Role.t) with Leader -> "Leader" | Follower -> "Follower" | Switch -> "Switch")];
    table [class_ "table table-hover"] (
      thead [] [
        tr [] ([
          th [] [txt "#"];
          th [] [txt "Dancer"];
        ] @ col_headers);
      ] ::
      (List.map (fun (target_id, bib_opt, passage, dancer) ->
        match passage, bib_opt with
        | Lib.Heat.Multiple { nth }, _ when nth > 1 -> null []
        | _,  Some bib ->
          tr [] ([
            td [] [txt "#%d" bib];
            td [] [txt "%s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)];
          ] @ cols ~target_id)
        | _, None ->
          tr [] [
            td
              [colspan (2 + List.length col_headers); class_ "text-danger"]
              [txt "Missing bib for %s %s" (Lib.Dancer.first_name dancer) (Lib.Dancer.last_name dancer)]
          ]
        ) dancers)
    );
  ]

let heat_table_couples ~switch ~dancer_map ~bib_map ~col_headers ~cols targets =
  let dancers =
    List.map (fun target_with_id ->
      let target_id = Lib.Target.With_id.id target_with_id in
      let target = Lib.Target.With_id.target target_with_id in
      let Lib.Target.Couple { leader; follower } = target in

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
      target_id, leader_bib_opt, leader, follower_bib_opt, follower
    ) targets
    |> List.sort (fun (_, b, _, _, _) (_, b', _, _, _) -> CCOrd.option Lib.Id.compare b b')
  in
  div [class_ "col"] [
    h5 [] [txt "Couples"];
    table [class_ "table table-hover"] (
      thead [] [
        tr [] ([
          th [] [txt "#"];
          th [] [txt "Leader"];
          th [] [txt "#"];
          th [] [txt "Follower"];
        ] @ col_headers);
      ] ::
      (List.map (fun (target_id, leader_bib_opt, leader, follow_bib_opt, follower) ->
        match leader_bib_opt, follow_bib_opt with
        | Some lbib, Some fbib ->
          tr [] ([
            td [] [txt "#%d" lbib];
            td [] [txt "%s %s" (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)];
            td [] [txt "#%d" fbib];
            td [] [txt "%s %s" (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower)];
          ] @ cols ~target_id)
        | _ ->
          tr [] [
            td
              [colspan (2 + List.length col_headers); class_ "text-danger"]
              [txt "Missing bib for %s %s & %s %s"
                    (Lib.Dancer.first_name leader) (Lib.Dancer.last_name leader)
                    (Lib.Dancer.first_name follower) (Lib.Dancer.last_name follower) ]
          ]
        ) dancers)
    );
  ]

let heat_table_trouples ~dancer_map ~bib_map ~col_headers ~cols targets =
  let dancers =
    List.map (fun target_with_id ->
      let target_id = Lib.Target.With_id.id target_with_id in
      let target = Lib.Target.With_id.target target_with_id in
      let Lib.Target.Trouple { target1; target2; target3; } = target in

      let bib1_opt, bib2_opt, bib3_opt =
        match Db.Bib.TMap.find_opt (Any target) bib_map with
        | None ->
          let bib1_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = target1; role = Switch; })) bib_map in
          let bib2_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = target2; role = Switch; })) bib_map in
          let bib3_opt = Db.Bib.TMap.find_opt (Lib.Target.Any (Single { target = target3; role = Switch; })) bib_map in
          bib1_opt, bib2_opt, bib3_opt
        | Some _bib as bib_opt ->
          bib_opt, bib_opt, bib_opt
      in

      let target1 = Lib.Id.Map.find target1 dancer_map in
      let target2 = Lib.Id.Map.find target2 dancer_map in
      let target3 = Lib.Id.Map.find target3 dancer_map in
      target_id, bib1_opt, target1, bib2_opt, target2, bib3_opt, target3
    ) targets
    |> List.sort (fun (_, b, _, _, _, _, _) (_, b', _, _, _, _, _) -> CCOrd.option Lib.Id.compare b b')
  in
  div [class_ "col"] [
    h5 [] [txt "Couples"];
    table [class_ "table table-hover"] (
      thead [] [
        tr [] ([
          th [] [txt "#"];
          th [] [txt "Target1"];
          th [] [txt "#"];
          th [] [txt "Target2"];
          th [] [txt "#"];
          th [] [txt "Target3"];
        ] @ col_headers);
      ] ::
      (List.map (fun (target_id, bib1_opt, target1, bib2_opt, target2, bib3_opt, target3) ->
        match bib1_opt, bib2_opt, bib3_opt with
        | Some bib1, Some bib2, Some bib3 ->
          tr [] ([
            td [] [txt "#%d" bib1];
            td [] [txt "%s %s" (Lib.Dancer.first_name target1) (Lib.Dancer.last_name target1)];
            td [] [txt "#%d" bib2];
            td [] [txt "%s %s" (Lib.Dancer.first_name target2) (Lib.Dancer.last_name target2)];
            td [] [txt "#%d" bib3];
            td [] [txt "%s %s" (Lib.Dancer.first_name target3) (Lib.Dancer.last_name target3)];
          ] @ cols ~target_id)
        | _ ->
          tr [] [
            td
              [colspan (2 + List.length col_headers); class_ "text-danger"]
              [txt "Missing bib for %s %s & %s %s & %s %s"
                    (Lib.Dancer.first_name target1) (Lib.Dancer.last_name target1)
                    (Lib.Dancer.first_name target2) (Lib.Dancer.last_name target2)
                    (Lib.Dancer.first_name target3) (Lib.Dancer.last_name target3)
              ]
          ]
        ) dancers)
    );
  ]

let switch_heat_view ~dancer_map ~judging ~bib_map ~col_headers ~cols ~i (heat : Lib.Heat.switch) =
  match heat.dancers, heat.couples with
  | [], [] -> null []
  | _ ->
    div [class_ "row py-3 border-bottom"] (
        h4 [] [if i = 0 then txt "Unallocated" else txt "Heat %d" i] :: (
        (match (judging : Lib.Judging.t) with
          | Switchers ->
            [heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~col_headers ~cols ~role:Switch heat.dancers]
          | Head { targets = `Switchers } ->
            [heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~col_headers ~cols ~role:Switch heat.dancers]
          | Couples | Head { targets = `Couples } ->
            [heat_table_couples ~switch:true ~dancer_map ~bib_map ~col_headers ~cols heat.couples]
          | _ -> assert false
        )))

let regular_heat_view ~dancer_map ~judging ~bib_map ~col_headers ~cols ~i (heat : Lib.Heat.regular) =
  match heat.leaders, heat.followers, heat.couples with
  | [], [], [] -> null []
  | _ ->
    div [class_ "row py-3 border-bottom"] (
        h4 [] [if i = 0 then txt "Unallocated" else txt "Heat %d" i] :: (
        (match (judging : Lib.Judging.t) with
          | Leaders ->
            [heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~col_headers ~cols ~role:Leader heat.leaders]
          | Followers ->
            [heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~col_headers ~cols ~role:Follower heat.followers]
          | Head { targets = `Singles } ->
            [heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~col_headers ~cols ~role:Leader heat.leaders;
            heat_table_singles ~dancer_map ~bib_map ~passages:heat.passages ~col_headers ~cols ~role:Follower heat.followers]
          | Couples | Head { targets = `Couples } ->
            [heat_table_couples ~switch:false ~dancer_map ~bib_map ~col_headers ~cols heat.couples]
          | _ -> assert false
        )))

let trouple_heat_view ~dancer_map ~judging ~bib_map ~col_headers ~cols ~i (heat : Lib.Heat.trouple) =
  match heat.trouples with
  | [] -> null []
  | _ ->
    div [class_ "row py-3 border-bottom"] (
        h4 [] [if i = 0 then txt "Unallocated" else txt "Heat %d" i] :: (
        (match (judging : Lib.Judging.t) with
          | Trouples | Head { targets = `Trouples } ->
            [heat_table_trouples ~dancer_map ~bib_map ~col_headers ~cols heat.trouples]
          | _ -> assert false
        )))

let switch_heats_view ~dancer_map ~judging ~bib_map ~unallocated ~col_headers ~cols heats =
  List.mapi (fun i (heat : Lib.Heat.switch) ->
    switch_heat_view ~dancer_map ~judging ~bib_map ~col_headers ~cols ~i heat
  ) (unallocated :: heats)

let regular_heats_view ~dancer_map ~judging ~bib_map ~unallocated ~col_headers ~cols heats =
  List.mapi (fun i (heat : Lib.Heat.regular) ->
    regular_heat_view ~dancer_map ~judging ~bib_map ~col_headers ~cols ~i heat
  ) (unallocated :: heats)

let trouple_heats_view ~dancer_map ~judging ~bib_map ~unallocated ~col_headers ~cols heats =
  List.mapi (fun i (heat : Lib.Heat.trouple) ->
    trouple_heat_view ~dancer_map ~judging ~bib_map ~col_headers ~cols ~i heat
  ) (unallocated :: heats)

let heat_view ~style ~csrf_tag ~dancer_map ~bib_map ~phase ~heat ~panel ~judge ~artefact_map =
  match Lib.Judge.judging ~eq:Lib.Id.equal panel judge with
  | None -> Other, null [] (* TODO: error *)
  | Some judging ->
    let judge = Lib.Id.Map.find judge dancer_map in
    let counter = counter ~judging ~phase in
    let col_headers = col_headers ~judging ~phase in
    let cols = cols ~counter ~phase ~judging ~judge ~style ~artefact_map in
    match (heat : Lib.Heat.t) with
    | Switch { heats; unallocated; } ->
      let l = Array.to_list heats in
      counter,
      form [method_ `POST; path_attr action Paths.Post.artefacts (Lib.Phase.id phase) (Lib.Dancer.id judge)] (
        csrf_tag ::
        switch_heats_view ~dancer_map ~judging ~bib_map ~unallocated ~col_headers ~cols l @
        [button
          [type_ "submit"; class_ "btn btn-primary"]
          [txt "Save Artefacts"] ]
      )
    | Regular { heats; unallocated; } ->
      let l = Array.to_list heats in
      counter,
      form [method_ `POST; path_attr action Paths.Post.artefacts (Lib.Phase.id phase) (Lib.Dancer.id judge)] (
        csrf_tag ::
        regular_heats_view ~dancer_map ~judging ~bib_map ~unallocated ~col_headers ~cols l @
        [button
          [type_ "submit"; class_ "btn btn-primary"]
          [txt "Save Artefacts"] ]
      )
    | Trouples { heats; unallocated; } ->
      let l = Array.to_list heats in
      counter,
      form [method_ `POST; path_attr action Paths.Post.artefacts (Lib.Phase.id phase) (Lib.Dancer.id judge)] (
        csrf_tag ::
        trouple_heats_view ~dancer_map ~judging ~bib_map ~unallocated ~col_headers ~cols l @
        [button
          [type_ "submit"; class_ "btn btn-primary"]
          [txt "Save Artefacts"] ]
      )

let counter_view ~comp ~phase ~judge = function
  | Other -> null []
  | Yans l ->
    let _, n_yes = Lib.Competition.next_round comp (Some (Lib.Phase.round phase)) in

    div [class_ "row border rounded mx-2 my-2 px-2 py-2"] [
      h6 [] [txt "Summary"];
      div [class_ "row align-center px-3 py-1"] [
        a [
          class_ "col btn btn-secondary mx-2";
          path_attr href Paths.Page.judge_artefacts_styled
            (Lib.Phase.id phase) (Lib.Dancer.id judge) "nums";
        ] [txt "1/2/3"];
        a [
          class_ "col btn btn-secondary mx-2";
          path_attr href Paths.Page.judge_artefacts_styled
            (Lib.Phase.id phase) (Lib.Dancer.id judge) "radio";
        ] [txt "No/Alt/Yes"];
      ];
      div [class_ "row"] (List.map (fun (criterion, c) ->
        div [class_ "col"] [
          txt "%s :" criterion;
          table [class_ "table border"] [
            tr [class_ "table-success border"] [
              td [] [
                txt "Yes: %d / %d" c.yes n_yes;
                if c.yes <> n_yes then
                  i [class_ "px-2 text-danger bi bi-exclamation-triangle-fill"] []
                else null [];
              ];
            ];
            tr [class_ "table-warning border"] [
              td [] [txt "Alt: %d" c.alt];
            ];
            tr [class_ "table-danger border"] [
              td [] [txt "No: %d" c.no];
            ];
          ]
        ]
        ) l)
    ]

let for_one_judge : Endpoint.t =
  Endpoint.get ()
    ~path:Paths.Page.judge_artefacts ~root:(Event [])
    ~render:(fun (style, csrf_tag, dancer_map, bib_map, comp, phase, heat, panel, judge, artefact_map) ->
        let counter, heats_views =
          heat_view ~style ~csrf_tag ~dancer_map ~bib_map ~phase ~heat ~panel ~judge:(Lib.Dancer.id judge) ~artefact_map
        in
        [
          h4
            [class_ "text-center"]
            [txt "Artefacts - %s %s" (Lib.Dancer.first_name judge) (Lib.Dancer.last_name judge)];
          counter_view ~comp ~phase ~judge counter;
          heats_views
        ]
      )
    ~query:(fun ~render ?user req st phase_id judge_id ->
        render @@
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* judge = Api.Dancer.get ~st judge_id in
        let* dancer_map = Api.Dancer.map ~st ?user () in
        let@? () = __POS__ %> msg "hello there !" in
        let* bib_map = Api.Bib.get_map ~st ?user ~ev comp in
        let* heat = Api.Heat.get ~st ?user ~ev ~comp phase in
        let@? () = __POS__ %> msg "testing..." in
        let* panel = Api.Panel.get ~st ?user ~ev ~comp phase in
        let@? () = __POS__ %> msg "artefact map ?" in
        let* artefact_map = Api.Artefact.get_map ~st ?user ~ev ~comp phase in
        let@? () = __POS__ %> msg "styling things" in
        let style =
          match Dream.query req "style" with
          | Some "nums" -> `Nums
          | Some "radio" -> `Radio
          | _ -> `Radio
        in
        let body =
          style, csrf_tag req, dancer_map, bib_map, comp, phase, heat, panel, judge, artefact_map
        in
        ok @@ Endpoint.Page { title = ""; body; }
      )

(* Updating artefacts *)
(* ************************************************************************* *)

let form_decode_yan = function
  | "1" -> Some Lib.Artefact.No
  | "2" -> Some Lib.Artefact.Alt
  | "3" -> Some Lib.Artefact.Yes
  | _ -> None

let split_form_name s =
  match String.split_on_char '-' s with
  | [target; name] -> int_of_string target, name
  | _ -> assert false

let rec parse_yans ~res ~criterions = function
  | [] -> res
  | ((s, _) :: _) as l ->
    let target, _ = split_form_name s in
    parse_yans_target ~res ~criterions ~target ~acc:[] l

and parse_yans_target ~res ~criterions ~target ~acc = function
    | [] -> parse_yan_record ~res ~criterions ~target ~acc []
    | ((s, v) :: r) as l ->
      let target', criterion = split_form_name s in
      if Lib.Id.equal target target' then
        parse_yans_target
        ~res ~criterions ~target
        ~acc:((criterion, form_decode_yan v) :: acc) r
      else parse_yan_record ~res ~criterions ~target ~acc l

and parse_yan_record ~res ~criterions ~target ~acc l =
  let yan_opt_list = List.map (fun criterion -> List.assoc_opt criterion acc) criterions in
  let yan_list = Option.bind (CCOption.sequence_l yan_opt_list) CCOption.sequence_l in
  let res =
    match yan_list with
    | Some yan_list -> (target, Lib.Artefact.Yans yan_list) :: res
    | None -> res
  in
  parse_yans ~res ~criterions l

let rec parse_ranks ~res = function
  | [] -> res
  | (target, rank) :: r ->
    let target_id = int_of_string target in
    let rank = Lib.Artefact.Rank (Lib.Rank.mk (int_of_string rank)) in
    let res = (target_id, rank) :: res in
    parse_ranks ~res r

let parse_form_results ~st ?user ~ev ~comp ~phase ~judge form_results =
  let* panel = Api.Panel.get ~st ?user ~ev ~comp phase in
  let judging = Lib.Judge.judging ~eq:Lib.Id.equal panel judge in
  let* heat = Api.Heat.get ~st ?user ~ev ~comp phase in
  let* l =
    let dancers =
      match heat with
      | Switch heat ->
        let dancers =
          match judging with
          | Some Switchers
          | Some Head { targets = `Switchers } ->
            let _map, switchs = Db.Heat.all_switch_judgement_targets heat in
            switchs
          | Some Couples | Some Head { targets = `Couples } ->
            let map = Db.Heat.all_switch_couple_judgement_targets heat in
            List.map fst (Lib.Id.Map.bindings map)
          | _ -> assert false
        in
        dancers
      | Regular reg ->
        begin match judging with
          | Some Leaders ->
            let _map, leaders, _followers = Db.Heat.all_single_judgement_targets reg in
            leaders
          | Some Followers ->
            let _map, _leaders, followers = Db.Heat.all_single_judgement_targets reg in
            followers
          | Some Head { targets = `Singles } ->
            let _map, leaders, followers = Db.Heat.all_single_judgement_targets reg in
            leaders @ followers
          | Some Couples | Some Head { targets = `Couples } ->
            let map = Db.Heat.all_couple_judgement_targets reg in
            List.map fst (Lib.Id.Map.bindings map)
          | _ -> assert false
        end
      | Trouples trouples ->
        let map = Db.Heat.all_trouple_judgement_targets trouples in
        List.map fst (Lib.Id.Map.bindings map)
    in
    let artefact_descr =
      match judging with
      | Some Head _ -> Lib.Phase.head_judge_artefact_descr phase
      | _ -> Lib.Phase.judge_artefact_descr phase
    in
    match artefact_descr with
    | Ranking ->
      let l = parse_ranks ~res:[] form_results in
      List.iter (fun (target, _) ->
          if List.mem target dancers then () else assert false
        ) l;
      ok l
    | Yans { criterions } ->
      let l = parse_yans ~res:[] ~criterions form_results in
      List.iter (fun (target, _) ->
          if List.mem target dancers then () else assert false
        ) l;
      ok l
  in
  ok @@ l

let post_artefacts : Endpoint.t =
  Endpoint.post ()
    ~path:Paths.Post.artefacts ~root:(Event [])
    ~render:(fun () -> [])
    ~query:(fun ~render ?user req st phase_id judge_id ->
        let%lwt form_data = Endpoint.get_form_data req in
        render @@
        let* form_data in
        let* phase = Api.Phase.get ~st ?user phase_id in
        let* comp = Api.Competition.get ~st ?user (Lib.Phase.competition phase) in
        let* ev = Api.Event.get ~st ?user (Lib.Competition.event comp) in
        let* judge = Api.Dancer.get ~st ?user judge_id in
        let* l = parse_form_results ~st ?user ~ev ~comp ~phase ~judge:judge_id form_data in
        let* () = Api.Artefact.set ~st ?user ~ev ~comp ~phase judge l in
        ok @@ Endpoint.Redirect (path_attr href Paths.Page.judge_artefacts phase_id judge_id)
      )

