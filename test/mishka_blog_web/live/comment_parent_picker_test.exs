# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlogWeb.Test.CommentParentPickerTest do
  @moduledoc """
  The Parent Comment box of the comment form, as a site's admin and as a master: it waits for the
  post, offers that post's comments alone, and on an edit leaves out the comment itself and the
  replies below it. A reply made with it is saved under the comment that was picked.
  """
  use MishkaBlog.ConnCase

  import Phoenix.LiveViewTest
  import MishkaBlog.Test.Factory

  alias MishkaBlog.Comment
  alias MishkaCmsCore.Runtime.States.SiteState

  require Ash.Query

  @await 5_000
  @form "#comment_form-form"

  setup %{conn: conn} do
    SiteState.clear()
    :persistent_term.put(:mishka_installed, true)
    on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

    home = create_site!(name: "localhost", host: "localhost", active: true, master: true)
    site = create_site!(name: "Site A", host: "site-a.localhost", active: true)
    Enum.each([home, site], &remember/1)

    post = create_blog_post!(site_id: site.id, title: "The chosen post")
    other_post = create_blog_post!(site_id: site.id, title: "Another post")
    comment = create_comment!(post_id: post.id, content: "First on the chosen post")
    reply = create_comment!(post_id: post.id, parent_comment_id: comment.id, content: "A reply")

    deeper =
      create_comment!(post_id: post.id, parent_comment_id: reply.id, content: "A deeper reply")

    {:ok,
     conn: conn,
     home: home,
     site: site,
     post: post,
     other_post: other_post,
     comment: comment,
     reply: reply,
     deeper: deeper,
     beside: create_comment!(post_id: post.id, content: "Second on the chosen post"),
     elsewhere: create_comment!(post_id: other_post.id, content: "On another post")}
  end

  defp remember(site),
    do: SiteState.save(Map.take(site, [:id, :name, :host, :priority, :active, :master]))

  defp as(:master, ctx) do
    user = create_user_with_permissions!(["*"], email: "the.master@example.com")
    signed_in(ctx.conn, user, ctx.home.host, true)
  end

  defp as(:site_admin, ctx) do
    user =
      create_user_with_permissions!(["*"], email: "admin.a@example.com", site_id: ctx.site.id)

    signed_in(ctx.conn, user, ctx.site.host, false)
  end

  defp signed_in(conn, user, host, master_mode?) do
    conn
    |> Map.put(:host, host)
    |> Map.update!(:req_headers, &[{"host", host} | List.keydelete(&1, "host", 0)])
    |> Plug.Test.init_test_session(%{})
    |> then(&if(master_mode?, do: Plug.Conn.put_session(&1, :master_mode, true), else: &1))
    |> AshAuthentication.Plug.Helpers.store_in_session(user)
  end

  defp open(conn) do
    {:ok, view, _html} = live(conn, "/admin/dashboard/blog/comments")
    render_async(view, @await)
    view
  end

  # The form reads the comment, and once it has it, the options of its pickers.
  defp loaded(view) do
    render_async(view, @await)
    render(view)
    render_async(view, @await)
    view
  end

  defp box(name), do: "#search-select-comment_form-#{name}"

  defp open_box(view, name) do
    view |> element(box(name)) |> render_hook("relation_focus", %{"filter" => name})
    render_async(view, @await)
    view
  end

  defp pick(view, name, id) do
    view = open_box(view, name)
    view |> element("#{box(name)} button[phx-value-id='#{id}']") |> render_click()
    render_async(view, @await)
    view
  end

  defp offered?(view, comment),
    do: has_element?(view, "#{box("parent_comment_id")} button[phx-value-id='#{comment.id}']")

  defp choose_site(view, :master, site), do: pick(view, "site_id", site.id)
  defp choose_site(view, :site_admin, _site), do: view

  for who <- [:site_admin, :master] do
    test "a new comment by a #{who} is offered the comments of its post, and saved under the one picked",
         ctx do
      view = unquote(who) |> as(ctx) |> open()
      view |> element("#add-comment-btn") |> render_click()
      view = choose_site(view, unquote(who), ctx.site)

      refute has_element?(view, box("parent_comment_id"))

      view = view |> pick("post_id", ctx.post.id) |> open_box("parent_comment_id")

      for comment <- [ctx.comment, ctx.reply, ctx.beside], do: assert(offered?(view, comment))
      refute offered?(view, ctx.elsewhere)

      view = pick(view, "parent_comment_id", ctx.beside.id)

      view
      |> form(@form, %{"form" => %{"content" => "An answer", "status" => "approved"}})
      |> render_submit()

      render_async(view, @await)

      assert [%{parent_comment_id: parent_id, post_id: post_id}] =
               Comment
               |> Ash.Query.for_read(:any_state, %{}, tenant: ctx.site.id, authorize?: false)
               |> Ash.Query.filter(content == "An answer")
               |> Ash.read!()

      assert {parent_id, post_id} == {ctx.beside.id, ctx.post.id}
      GenServer.stop(view.pid)
    end

    test "an edit by a #{who} leaves out the comment itself and the replies below it", ctx do
      view = unquote(who) |> as(ctx) |> open()

      view
      |> element(~s([phx-click*="#{ctx.comment.id}"][phx-click*='"event":"edit"']))
      |> render_click()

      view = view |> loaded() |> open_box("parent_comment_id")

      assert offered?(view, ctx.beside)

      for comment <- [ctx.comment, ctx.reply, ctx.deeper, ctx.elsewhere],
          do: refute(offered?(view, comment))

      GenServer.stop(view.pid)
    end
  end
end
