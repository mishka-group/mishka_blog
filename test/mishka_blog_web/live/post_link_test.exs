# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlogWeb.Test.PostLinkTest do
  @moduledoc """
  The address of one post (`?post=<id>` on the posts page), which an agent receipt's "Open the
  record" leads to (`MishkaBlog.Plugins.ReceiptLinks`): it opens the post in its form for a site
  admin and a master, once, and says so when the post is gone, archived, another site's or no id.
  """
  use MishkaBlog.ConnCase

  import Phoenix.LiveViewTest
  import MishkaBlog.Test.Factory

  alias MishkaBlog.Plugins.ReceiptLinks
  alias MishkaCmsCore.Runtime.States.SiteState

  @posts "/admin/dashboard/blog/posts"
  @await 5_000
  @form "#post_form-form"
  @title "#post_form-form_title"

  setup %{conn: conn} do
    SiteState.clear()
    :persistent_term.put(:mishka_installed, true)
    on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

    home = create_site!(name: "localhost", host: "localhost", active: true, master: true)
    site = create_site!(host: "one.localhost", active: true)

    for one <- [home, site] do
      one
      |> Map.take([:id, :name, :host, :priority, :active, :master])
      |> SiteState.save()
    end

    {:ok, conn: conn, site: site, post: create_blog_post!(site_id: site.id, title: "The one")}
  end

  defp open(conn, host, user, address) do
    {:ok, view, _html} =
      conn
      |> Map.put(:host, host)
      |> Map.update!(:req_headers, &[{"host", host} | List.keydelete(&1, "host", 0)])
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)
      |> live(address)

    render_async(view, @await)
    view
  end

  defp link(id, resource \\ "MishkaBlog.BlogPost") do
    {:reply, %{link: link}} =
      ReceiptLinks.call(%{resource: resource, subject_id: id, link: nil, site_id: nil})

    link
  end

  defp admin(site), do: create_user_with_permissions!(["*"], site_id: site.id)

  test "a receipt of a post leads to it, open in its form, for a site admin and a master", ctx do
    %{path: path} = link(ctx.post.id)
    assert path == @posts <> "?post=" <> ctx.post.id

    for {host, user} <- [
          {ctx.site.host, admin(ctx.site)},
          {"localhost", create_user_with_permissions!(["*"], site_id: nil)}
        ] do
      view = open(ctx.conn, host, user, path)

      assert has_element?(view, "#{@form}[method=put]")
      assert has_element?(view, "#{@title}[value='The one']")
      assert_push_event(view, "gervaz:exec-js", %{target: "blog-post-form-modal"})
    end
  end

  test "only a post has a link of the blog's", ctx do
    assert link(ctx.post.id, "MishkaBlog.Tag") == nil
    assert link(nil) == nil

    kept = %{label: "Elsewhere", path: "/admin"}
    asked = %{resource: "MishkaBlog.BlogPost", subject_id: ctx.post.id, link: kept}
    assert {:reply, %{link: ^kept}} = ReceiptLinks.call(asked)
  end

  test "a post that is not there to read opens no form and says so", ctx do
    other = create_site!(host: "two.localhost", active: true)
    archived = create_blog_post!(site_id: ctx.site.id, title: "Archived")
    Ash.destroy!(archived, authorize?: false, tenant: ctx.site.id)

    ids = [
      Ecto.UUID.generate(),
      "not-an-id",
      archived.id,
      create_blog_post!(site_id: other.id, title: "Theirs").id
    ]

    for id <- ids do
      view = open(ctx.conn, ctx.site.host, admin(ctx.site), @posts <> "?post=" <> id)

      assert has_element?(view, "#flash-error", "Post not found or access denied")
      assert has_element?(view, "#{@form}[method=post]")
      refute_push_event(view, "gervaz:exec-js", %{target: "blog-post-form-modal"})
    end
  end

  test "a change of the address that keeps the post leaves the form as it is", ctx do
    path = link(ctx.post.id).path
    view = open(ctx.conn, ctx.site.host, admin(ctx.site), path)

    view
    |> form(@form, %{"form" => %{"title" => "Being typed"}})
    |> render_change(%{"_target" => ["form", "title"]})

    render_async(view, @await)
    render_patch(view, path <> "&posts_page=1")
    render_async(view, @await)

    assert has_element?(view, "#{@title}[value='Being typed']")
  end
end
