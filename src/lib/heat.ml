
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Type definitions *)
(* ************************************************************************* *)

type passage_kind =
  | Only
  | Multiple of { nth : int; }

(* Jack&Jill, Strictly, All-In heats *)

(* TODO: we may want to refactor the competitions kinds (and associated heats),
   by distinguishing different axes :
   1) how many people dance (the regular 2, or 3, or more ?)
   2) the sets of competitors:
      - Jack&Jill, that is a set of leaders and a set of followers
      - Switchs, that is a single set of switchers
      - strictlys, that is a set of couples
      - trouples, that is a set of trouples
*)

type switch = {
  dancers : ([`Single], Dancer.id) Target.With_id.t list;
  couples : ([`Couple], Dancer.id) Target.With_id.t list;
  passages : passage_kind Id.Map.t;
}

type regular = {
  leaders : ([`Single], Dancer.id) Target.With_id.t list;
  followers : ([`Single], Dancer.id) Target.With_id.t list;
  couples : ([`Couple], Dancer.id) Target.With_id.t list;
  passages : passage_kind Id.Map.t;
}

type trouple = {
  trouples : ([`Trouple], Dancer.id) Target.With_id.t list;
}

type 'a heats = {
  unallocated : 'a;
  heats : 'a array;
}

type t =
  | Switch of switch heats
  | Regular of regular heats
  | Trouples of trouple heats
  (* in the future add other kind of pools for fun comps, e.g. steal/switch *)

