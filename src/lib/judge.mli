
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Type definitions *)
(* ************************************************************************* *)

type id = Id.t
(** Alias for ids *)

type switch = {
  dancers : Dancer.id list;
  head : Dancer.id option;
}
(** Judge Panel for a phase with individual scoring with switchers. *)

type singles = {
  leaders : Dancer.id list;
  followers : Dancer.id list;
  head : Dancer.id option;
}
(** Judge Panel for a phase with individual scoring. *)

type couples = {
  couples : Dancer.id list;
  head : Dancer.id option;
}
(** Judge panel for a phase with couple scoring. *)

type trouples = {
  trouples : Dancer.id list;
  head : Dancer.id option;
}
(** Judge panel for a phase with trouple scoring. *)

type panel =
  | Switch of switch
  | Singles of singles
  | Couples of couples
  | Trouples of trouples (**)
(** General type for a panel of judges. *)

val print : Format.formatter -> panel -> unit

val judging : panel -> Dancer.t -> Judging.t option
