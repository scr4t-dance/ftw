
(* This file is free software, part of FTW. See file "LICENSE" for more information *)

open! Html
open! Syntax

(* Type *)
(* ************************************************************************* *)

type t = unit

type 'a page = {
  title : string;
  body : 'a;
}

type 'a html =
  | Page of 'a page
  | Redirect of Dream_html.attr

type Lib.Error.descr +=
  | Form_error


(* Helpers *)
(* ************************************************************************* *)

let[@inline] html_render ~root ~render req = function
  | Ok Page { title; body; } ->
    Template.render ~local:true ~root ~title req `OK (render body)
  | Ok Redirect redirect_url ->
    redirect req redirect_url
  | Error Lib.Error.{ ctx; descr; } ->
    let status, msg = Error.descr_ret descr in
    Template.render req status
      ~local:true ~root ~title:"Error" [
      table [class_ "table table-hover"] [
        tbody [] (
          (List.map (fun (frame : Lib.Error.frame) ->
               let file, pos1, pos2, pos3 = frame.pos in
               tr [] [
                 td [] [txt "%s, line %d char %d to %d" file pos1 pos2 pos3];
                 td [] [txt "%t" frame.msg];
               ]
             ) ctx) @
          [tr [] [td [colspan 2] [txt "%t" msg]]]
        )
      ]
    ]

let[@inline] htmx_render ~render = function
  | Ok `Body data ->
    respond @@ Dream_html.concat (null []) (render data)
  | Ok `Trigger htmx_event ->
    let%lwt response = respond @@ null [] in
    Dream_htmx.set_trigger htmx_event response;
    Lwt.return response
  | Ok `Refresh action ->
    let%lwt () = action in
    let%lwt response = respond @@ null [] in
    Dream_htmx.refresh response;
    Lwt.return response
  | Ok `Redirect url ->
    let%lwt url in
    let%lwt response = respond @@ null [] in
    Dream_htmx.redirect url response;
    Lwt.return response
  | Error Lib.Error.{ ctx = _; descr; } ->
    let _status, msg = Error.descr_ret descr in
    respond (p [] [txt "%t" msg])

let get_form_data req =
  match%lwt Dream.form req with
  | `Many_tokens _
  | `Missing_token _
  | `Invalid_token _
  | `Wrong_session _
  | `Expired (_, _)
  | `Wrong_content_type -> Lwt.return @@ err Form_error
  | `Ok form_data -> Lwt.return @@ ok form_data

let form_parse ~form req =
  let%lwt form_data = get_form_data req in
  Lwt.return @@
  let* form_data in
  match Form.validate form form_data with
  | Error _errs -> err Form_error
  | Ok form_result -> ok form_result

let _mk_get_page ~root ~query ~render =
  let[@inline] page req =
    State.get req @@ fun st ->
    let user = User.get req in
    let render = html_render ~root ~render req in
    ((query[@inlined hint]) ~render ?user req st)
  in
  page

let _mk_get_htmx ~query ~render =
  let[@inline] page req =
    State.get req @@ fun st ->
    let user = User.get req in
    let render = htmx_render ~render in
    ((query[@inlined hint]) ~render ?user req st)
  in
  page

let _mk_post_page ~root ~query ~render =
  let[@inline] page req =
    State.get req @@ fun st ->
    let user = User.get req in
    let render = html_render ~root ~render req in
    query ~render ?user req st
  in
  page

let _mk_post_htmx ~query ~render =
  let[@inline] page req =
    State.get req @@ fun st ->
    let user = User.get req in
    let render = htmx_render ~render in
    query ~render ?user req st
  in
  page



(* Endpoints *)
(* ************************************************************************* *)

let get ~path ~root ~query ~render () : t =
  Routes.mk_page path (_mk_get_page ~root ~query ~render)

let post ~path ~root ~query ~render () : t =
  Routes.mk_post path (_mk_post_page ~root ~query ~render)

let htmx_get ~path ~query ~render () : t =
  Routes.mk_api_get path (_mk_get_htmx ~query ~render)

let htmx_post ~path ~query ~render () : t =
  Routes.mk_api_post path (_mk_post_htmx ~query ~render)


