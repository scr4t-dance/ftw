
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Type definitions *)
(* ************************************************************************* *)

type id = Id.t

type 'a switch = {
  dancers : 'a list;
  head : 'a option;
}

type 'a singles = {
  leaders : 'a list;
  followers : 'a list;
  head : 'a option;
}

type 'a couples = {
  couples : 'a list;
  head : 'a option;
}

type 'a trouples = {
  trouples : 'a list;
  head : 'a option;
}

type 'a panel =
  | Switch of 'a switch
  | Singles of 'a singles
  | Couples of 'a couples
  | Trouples of 'a trouples

let print_head pp fmt = function
  | None -> ()
  | Some judge -> Format.fprintf fmt "[%a] " pp judge

let print_list pp fmt l =
  let pp_sep fmt () = Format.fprintf fmt ", " in
  Format.pp_print_list ~pp_sep pp fmt l

let print pp fmt = function
  | Switch { dancers; head; } ->
    Format.fprintf fmt "%a%a"
      (print_head pp) head (print_list pp) dancers
  | Singles { head; leaders; followers; } ->
    Format.fprintf fmt "%a%a / %a"
      (print_head pp) head (print_list pp) leaders (print_list pp) followers
  | Couples { head; couples; } ->
    Format.fprintf fmt "%a%a"
      (print_head pp) head (print_list pp) couples
  | Trouples { head; trouples; } ->
    Format.fprintf fmt "%a%a"
      (print_head pp) head (print_list pp) trouples

let map ~f = function
  | Switch { dancers; head; } ->
    Switch { dancers = List.map f dancers;
             head = Option.map f head; }
  | Singles { leaders; followers; head; } ->
    Singles { leaders = List.map f leaders;
              followers = List.map f followers;
              head = Option.map f head; }
  | Couples { couples; head; } ->
    Couples { couples = List.map f couples;
              head = Option.map f head; }
  | Trouples { trouples; head; } ->
    Trouples { trouples = List.map f trouples;
               head = Option.map f head; }

let judging ~eq panel dancer =
  match panel with
  | Switch { dancers; head; } ->
    if Option.equal eq head (Some dancer) then Some (Judging.Head { targets = `Switchers })
    else if List.exists (eq dancer) dancers then Some Judging.Switchers
    else None
  | Singles { head; leaders; followers; } ->
    if Option.equal eq head (Some dancer) then Some (Judging.Head { targets = `Singles })
    else if List.exists (eq dancer) leaders then Some Judging.Leaders
    else if List.exists (eq dancer) followers then Some Judging.Followers
    else None (* TODO : mock judges *)
  | Couples { head; couples; } ->
    if Option.equal eq head (Some dancer) then Some (Judging.Head { targets = `Couples })
    else if List.exists (eq dancer) couples then Some Judging.Couples
    else None
  | Trouples { head; trouples; } ->
    if Option.equal eq head (Some dancer) then Some (Judging.Head { targets = `Trouples })
    else if List.exists (eq dancer) trouples then Some Judging.Trouples
    else None

