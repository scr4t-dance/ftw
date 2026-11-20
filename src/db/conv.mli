
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* TODO: more doc *)

open! Lib.Syntax

(* Type definitions & creation *)
(* ************************************************************************* *)

type Lib.Error.descr += Error of msg

type 'a t = private
  | Conv : ('b, 'a) Sqlite3_utils.Ty.t * 'b -> 'a t

(* Useful dfinitions *)
(* ************************************************************************* *)

val (@>>) :
  ('a, 'b) Sqlite3_utils.Ty.t ->
  ('b, 'c) Sqlite3_utils.Ty.t ->
  ('a, 'c) Sqlite3_utils.Ty.t

val mk : ('a, 'b) Sqlite3_utils.Ty.t -> 'a -> 'b t

val int : int t
val string : string t

