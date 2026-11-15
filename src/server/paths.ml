
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Dream_html

let apply path = path_attr (uri_attr "") path
let render = snd


(* Paths *)
(* ************************************************************************* *)

module Page = struct

  (* root things *)
  let%path index = "/index"

  (* auth/user paths *)
  let%path login = "/login"

  (* events management *)
  let%path events = "/events"
  let%path event = "/event/%d"
  let%path event_create = "/create/event"

  let%path judges = "/judges"



  let%path dancers = "/dancers"
  let%path dancer = "/dancer/%d"

  let%path event_distrib = "/event/%d/distrib"
  let%path event_bibs = "/event/%d/bibs"
  let%path event_promotions = "/event/%d/promotions"

  let%path comp = "/comp/%d"
  let%path comp_create = "/create/comp"
  let%path comp_bibs = "/comp/%d/bibs"

  let%path phase = "/phase/%d"

  let%path judge_artefacts = "/phase/%d/artefacts/%d"
  let%path judge_artefacts_styled = "/phase/%d/artefacts/%d?style=%s"

  let%path user = "user"
  let%path infos = "/infos"

end

module Htmx = struct

  let%path login = "/htmx/login"
  let%path logout = "/htmx/logout"
  let%path set_passwd = "/htmx/setpwd"

  let events = Dream_html.path "/htmx/events" "/htmx/events?before=%d"



  let%path event_reg = "/htmx/event/%d/reg"
  let%path event_start = "/htmx/event/%d/start"
  let%path distrib_dancer_add = "/htmx/event/%d/distrib-add"

  let%path comp_view = "/htmx/comp/%d"
  let%path comp_distrib = "/htmx/comp/%d/distrib"
  let%path comp_start = "/htmx/comp/%d/start"

  let%path phase_view = "/htmx/phase/%d"
  let%path phase_regen = "/htmx/phase/%d/regen"
  let%path phase_start = "/htmx/phase/%d/start"
  let%path phase_pairing = "/htmx/phase/%d/pair"
  let%path phase_unpairing = "/htmx/phase/%d/unpair"
  let%path phase_scoring = "/htmx/phase/%d/score"
  let%path phase_finish = "/htmx/phase/%d/finish"

  let%path artefacts_view = "/htmx/phase/%d/artefacts"

  let%path distrib_add = "/htmx/distrib/add"
  let%path distrib_delete = "/htmx/distrib/delete"

end

module Post = struct

  let%path dancers = "/dancers"
  let%path event_create = "/create/event"
  let%path event_distrib = "/event/%d/distrib"
  let%path artefacts = "/artefacts/%d/%d"

end
