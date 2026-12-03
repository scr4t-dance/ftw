
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Type definitions *)
(* ************************************************************************* *)

type id = Id.t
(** Alias for ids *)

type 'a switch = {
  dancers : 'a list;
  head : 'a option;
}
(** Judge Panel for a phase with individual scoring with switchers. *)

type 'a singles = {
  leaders : 'a list;
  followers : 'a list;
  head : 'a option;
}
(** Judge Panel for a phase with individual scoring. *)

type 'a couples = {
  couples : 'a list;
  head : 'a option;
}
(** Judge panel for a phase with couple scoring. *)

type 'a trouples = {
  trouples : 'a list;
  head : 'a option;
}
(** Judge panel for a phase with trouple scoring. *)

type 'a panel =
  | Switch of 'a switch
  | Singles of 'a singles
  | Couples of 'a couples
  | Trouples of 'a trouples (**)
(** General type for a panel of judges. *)

val print :
  (Format.formatter -> 'a -> unit) ->
  Format.formatter -> 'a panel -> unit

val map : f:('a -> 'b) -> 'a panel -> 'b panel

val judging :
  eq:('a -> 'a -> bool) ->
  'a panel -> 'a -> Judging.t option
