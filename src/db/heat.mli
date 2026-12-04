
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open Lib.Heat

(* Serialization *)
(* ************************************************************************* *)

val switch_heat_to_toml : switch -> Otoml.t
val switch_heats_to_toml : switch heats -> Otoml.t
val regular_heat_to_toml : regular -> Otoml.t
val regular_heats_to_toml : regular heats -> Otoml.t
val trouple_heat_to_toml : trouple -> Otoml.t
val trouple_heats_to_toml : trouple heats -> Otoml.t

val switch_heat_of_toml : Otoml.t -> switch
val switch_heats_of_toml : Otoml.t -> switch heats
val regular_heat_of_toml : Otoml.t -> regular
val regular_heats_of_toml : Otoml.t -> regular heats
val trouple_heat_of_toml : Otoml.t -> trouple
val trouple_heats_of_toml : Otoml.t -> trouple heats


(* Heat helpers *)
(* ************************************************************************* *)

val all_switch_judgement_targets : switch heats ->
  ([ `Single ], Lib.Id.t) Lib.Target.t Lib.Id.Map.t * Lib.Id.t list

val all_switch_couple_judgement_targets : switch heats ->
  ([ `Couple ], Lib.Id.t) Lib.Target.t Lib.Id.Map.t

val all_single_judgement_targets : regular heats ->
  ([ `Single ], Lib.Id.t) Lib.Target.t Lib.Id.Map.t * Lib.Id.t list * Lib.Id.t list

val all_couple_judgement_targets : regular heats ->
  ([ `Couple ], Lib.Id.t) Lib.Target.t Lib.Id.Map.t

val all_trouple_judgement_targets : trouple heats ->
  ([ `Trouple ], Lib.Id.t) Lib.Target.t Lib.Id.Map.t


(* DB interaction *)
(* ************************************************************************* *)

(* TODO: review/remove these *)
val clear : st:State.t -> phase:Lib.Id.t -> unit

val regen_switchs :
  st:State.t -> phase:Lib.Phase.id ->
  forbidden_pairs:Lib.Forbidden.t list ->
  ?tries:int -> ?early:(int * (Lib.Dancer.id list)) -> ?late:(int * (Lib.Dancer.id list)) ->
  min:int -> max:int -> Lib.Heat.t -> unit

val regen_singles :
  st:State.t -> phase:Lib.Phase.id ->
  forbidden_pairs:Lib.Forbidden.t list ->
  ?tries:int -> ?early:(int * (Lib.Dancer.id list)) -> ?late:(int * (Lib.Dancer.id list)) ->
  min:int -> max:int -> Lib.Heat.t -> unit

val regen_couples :
  st:State.t -> phase:Lib.Phase.id ->
  ?tries:int -> ?early:(int * (Lib.Dancer.id list)) -> ?late:(int * (Lib.Dancer.id list)) ->
  min:int -> max:int -> Lib.Heat.t -> unit

val regen_trouples :
  st:State.t -> phase:Lib.Phase.id ->
  ?tries:int -> ?early:(int * (Lib.Dancer.id list)) -> ?late:(int * (Lib.Dancer.id list)) ->
  min:int -> max:int -> Lib.Heat.t -> unit

val init :
    st:State.t -> phase:Lib.Phase.t ->
    Lib.Dancer.id Lib.Target.any list -> int * int * int

val add_single :
  st:State.t -> phase:Lib.Phase.id ->
  heat:int -> role:Lib.Role.t -> Lib.Dancer.id -> Lib.Target.id

val add_couple :
  st:State.t -> phase:Lib.Phase.id ->
  heat:int -> leader:Lib.Dancer.id -> follower:Lib.Dancer.id -> Lib.Target.id

val delete_one : st:State.t -> Lib.Target.id -> unit

val get_one : st:State.t -> Lib.Target.id -> Lib.Id.t Lib.Target.any

val get : st:State.t -> comp:Lib.Competition.t -> phase:Lib.Phase.t -> Lib.Heat.t

val get_map : st:State.t -> phase:Lib.Phase.t -> Lib.Id.t Lib.Target.any Lib.Id.Map.t

