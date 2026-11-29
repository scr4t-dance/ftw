
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Type definitions *)
(* ************************************************************************* *)

(* TODO: split this into a regular role for leaders/followers,
   and an "extended" role for switchs, troupels, etc... *)
type t =
  | Switch
  | Leader
  | Follower
[@@deriving compare, equal]

(* Usual functions *)
(* ************************************************************************* *)

let print fmt = function
  | Switch -> Format.fprintf fmt "Switch"
  | Leader -> Format.fprintf fmt "Leader"
  | Follower -> Format.fprintf fmt "Follower"

let print_compact fmt = function
  | Switch -> Format.fprintf fmt "S"
  | Leader -> Format.fprintf fmt "L"
  | Follower -> Format.fprintf fmt "F"

module Aux = struct
  type nonrec t = t
  let compare = compare
end

module Set = Set.Make(Aux)
module Map = Map.Make(Aux)


