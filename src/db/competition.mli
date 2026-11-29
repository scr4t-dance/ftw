
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* DB read *)
(* ************************************************************************* *)

val conv : Lib.Competition.t res Conv.t

val get : st:State.t -> Lib.Competition.id -> Lib.Competition.t res
(** Get an event from its id.
    @raise Stdlib.Not_found if the competition is not found. *)

val from_event : st:State.t -> Lib.Event.id -> Lib.Competition.t list res
(** Get the list of all competitions that belong to a given event. *)

val ids_from_event : st:State.t -> Lib.Event.id -> Lib.Competition.id list res
(** Get the list of all competitions that belong to a given event. *)

val phases : st:State.t -> Lib.Competition.t -> Lib.Phase.t list res

val round : st:State.t -> Lib.Competition.t -> Lib.Round.t -> Lib.Phase.t option res


(* DB writes *)
(* ************************************************************************* *)

val create :
  st:State.t -> event_id:Lib.Event.id ->
  status:Lib.Competition.status -> public:bool -> ?check_divs:bool ->
  name:string -> kind:Lib.Kind.t -> category:Lib.Category.t ->
  n_leaders:int -> n_follows:int -> n_switchs:int ->
  unit -> Lib.Competition.t res
(** Create a new competition *)

val update : st:State.t -> Lib.Competition.t -> unit res

val import :
  st:State.t -> id:Lib.Competition.id -> status:Lib.Competition.status -> public:bool ->
  event_id:Lib.Event.id -> ?check_divs:bool ->
  name:string -> kind:Lib.Kind.t -> category:Lib.Category.t ->
  n_leaders:int -> n_follows:int -> n_switchs:int ->
  unit -> unit res
(** Import a competition (including id). *)

