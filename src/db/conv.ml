
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Lib.Syntax

(* Type *)
(* ************************************************************************* *)

type Lib.Error.descr += Error of msg

type 'a t =
  | Conv : ('b, 'a) Sqlite3_utils.Ty.t * 'b -> 'a t


(* Misc *)
(* ************************************************************************* *)

let (@>>) = Sqlite3_utils.Ty.(@>>)

(* Creation *)
(* ************************************************************************* *)

let mk p res = Conv (p, res)

let int = mk Sqlite3_utils.Ty.([int]) (fun i -> i)
let string = mk Sqlite3_utils.Ty.([text]) (fun s -> s)

