
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* helpers *)
(* ************************************************************************* *)

(* TODO: factorize this code with the one in `competition.ml` *)
let find_ev ~st ?ev comp =
  match ev with
  | Some ev -> ok ev
  | None -> Db.Event.get ~st:(State.db st) (Lib.Competition.event comp)


(* Bib getters *)
(* ************************************************************************* *)

let get ~st ?user ?ev ~comp bib =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Bibs_view { ev }) in
  let target = Db.Bib.get ~st:(State.db st) ~competition:(Lib.Competition.id comp) ~bib in
  ok target

let get_map ~st ?user ?ev comp =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Bibs_view { ev }) in
  let map = Db.Bib.get_map ~st:(State.db st) ~comp in
  ok map

let get_all ~st ?user ?ev comp =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Bibs_view { ev }) in
  let l = Db.Bib.get_all ~st:(State.db st) ~competition:(Lib.Competition.id comp) in
  ok l

let find ~st ?user ?ev ~comp target =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Bibs_view { ev }) in
  let opt = Db.Bib.find ~st:(State.db st) ~comp target in
  match opt with
  | None -> ok None
  | Some (bib, _) -> ok (Some bib)

(* Bib setters *)
(* ************************************************************************* *)

let add ~st ?user ?ev ~comp target bib =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Bibs_modify { ev }) in
  let () = Db.Bib.add ~st:(State.db st) ~competition:(Lib.Competition.id comp) ~bib ~target in
  ok ()

let delete ~st ?user ?ev ~comp bib =
  let* ev = find_ev ~st ?ev comp in
  let* () = Permission.ensure ~st ?user (Bibs_modify { ev }) in
  let () = Db.Bib.delete ~st:(State.db st) ~competition:(Lib.Competition.id comp) ~bib in
  ok ()

