
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

(* Ftw_core import *)
(* ************************************************************************* *)

open Lib.Judging

(* Serialization *)
(* ************************************************************************* *)

let to_string = function
  | Head { targets = `Switchers } -> "Head(switchers)"
  | Head { targets = `Singles } -> "Head(singles)"
  | Head { targets = `Couples } -> "Head(couples)"
  | Head { targets = `Trouples } -> "Head(trouples)"
  | Switchers -> "Switchers"
  | Leaders -> "Leaders"
  | Followers -> "Followers"
  | Couples -> "Couples"
  | Trouples -> "Trouples"


(* DB interaction *)
(* ************************************************************************* *)

let to_int = function
  | Head { targets = `Switchers; } -> 8
  | Head { targets = `Singles; } -> 0
  | Head { targets = `Couples; } -> 4
  | Head { targets = `Trouples; } -> 5
  | Switchers -> 6
  | Leaders -> 1
  | Followers -> 2
  | Couples -> 3
  | Trouples -> 7

let of_int = function
  | 8 -> Head { targets = `Switchers }
  | 0 -> Head { targets = `Singles }
  | 4 -> Head { targets = `Couples }
  | 5 -> Head { targets = `Trouples }
  | 6 -> Switchers
  | 1 -> Leaders
  | 2 -> Followers
  | 3 -> Couples
  | 7 -> Trouples
  | _ -> failwith "incorrect judging"

let p = Id.p

let conv =
  Conv.mk Sqlite3_utils.Ty.[int] of_int

let () =
  State.add_init_descr_table ()
    ~table_name:"judging_names" ~to_int
    ~to_descr:to_string ~db:Main ~values:[
      Head { targets = `Switchers};
      Head { targets = `Singles};
      Head { targets = `Couples};
      Head { targets = `Trouples};
      Switchers; Leaders; Followers; Couples; Trouples;
    ]

