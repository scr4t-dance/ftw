
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* DB interaction *)
(* ************************************************************************* *)

val get :
  st:State.t -> Lib.Event.id -> Lib.Event.t Syntax.res
(** Get an event from its id.
    @raise Stdlib.Not_found if the event is not found. *)

val list : st:State.t -> Lib.Event.id list res
(** List all events *)

val list_before :
  st:State.t -> n:int -> Lib.Event.id option -> Lib.Event.id list res
(** List events from one specific year *)

val update : st:State.t -> Lib.Event.t -> unit res
(** Update an event. *)

val create : st:State.t ->
  name:string -> short_name:string ->
  start_date:Lib.Date.t -> end_date:Lib.Date.t ->
  public:bool -> status:Lib.Event.status ->
  Lib.Event.id res
(** Create a new event. *)

val import : st:State.t -> id:Lib.Event.id ->
  name:string -> short_name:string ->
  start_date:Lib.Date.t -> end_date:Lib.Date.t ->
  public:bool -> status:Lib.Event.status ->
  unit res
(** Import an event with a fixed id. *)

