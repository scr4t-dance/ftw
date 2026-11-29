
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Phase getters *)
(* ************************************************************************* *)

val get :
  st:State.t -> ?user:User.t ->
  ?ev:Lib.Event.t -> ?comp:Lib.Competition.t ->
  Lib.Phase.id -> Lib.Phase.t res


(* Phase setters *)
(* ************************************************************************* *)

val clear_and_delete :
  st:State.t -> ?user:User.t ->
  ?ev:Lib.Event.t -> ?comp:Lib.Competition.t ->
  Lib.Phase.t -> unit res

val update :
  st:State.t -> ?user:User.t ->
  ?ev:Lib.Event.t -> ?comp:Lib.Competition.t ->
  Lib.Phase.t -> unit res


(* Phase Ranking *)
(* ************************************************************************* *)

module Ranking : sig

  val compute :
    st:Db.State.t -> comp:Lib.Competition.t -> phase:Lib.Phase.t ->
    Lib.Id.t Lib.Phase.any_ranking

  val targets_in_range :
    'a Lib.Phase.any_ranking -> Lib.Rank.t -> Lib.Rank.t -> 'a list option

end
