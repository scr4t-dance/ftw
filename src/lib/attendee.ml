
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Syntax

(* Type definitions *)
(* ************************************************************************* *)

type t = {
  first_name : string;
  last_name : string;
}

let last_name t = t.last_name
let first_name t = t.first_name
