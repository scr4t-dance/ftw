
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* DB interaction *)
(* ************************************************************************* *)

val conv : Lib.Phase.t res Conv.t

val get : st:State.t -> Lib.Phase.id -> Lib.Phase.t res
(** Get an event from its id.
    @raise Stdlib.Not_found if the phase is not found. *)

val create :
  st:State.t -> Lib.Competition.id -> Lib.Round.t -> status:Lib.Phase.status ->
  ranking_algorithm:Lib.Ranking.Algorithm.t ->
  judge_artefact_descr:Lib.Artefact.Descr.t ->
  head_judge_artefact_descr:Lib.Artefact.Descr.t ->
  Lib.Phase.t res
(** Create a new phase *)

val update : st:State.t -> Lib.Phase.t -> unit res
(** Update the details of a phase. *)

val delete : st:State.t -> Lib.Phase.id -> unit res
(** Delete a phase. *)

