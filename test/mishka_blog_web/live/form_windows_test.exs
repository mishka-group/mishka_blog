# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlogWeb.Test.FormWindowsTest do
  @moduledoc """
  The add and edit window of every dashboard list (`MishkaBlogWeb.Live.Admin.Dashboard.FormWindow`):
  its close button, Escape and the form's Cancel close it at once while its form holds nothing new,
  and ask "Discard your changes?" once something is typed or a picture is chosen. A link, or the browser's Back, that
  would leave the page asks the same.
  """
  use MishkaBlog.ConnCase

  import Phoenix.LiveViewTest
  import MishkaBlog.Test.Factory

  alias MishkaBlog.{Blogger, BlogPost, Collection, Comment, Tag, Team}
  alias MishkaCmsCore.Runtime.States.SiteState
  alias MishkaGervaz.Resource.Info.Form, as: FormInfo

  @await 5_000
  @dashboard "/admin/dashboard/blog"
  @question "#admin-question-dialog"

  @pages [
    {BlogPost, "/posts", "#add-post-btn", "blog-post-form-modal", "title"},
    {Collection, "/collections", "#add-collection-btn", "collection-form-modal", "name"},
    {Tag, "/tags", "#add-tag-btn", "blog-tag-form-modal", "name"},
    {Team, "/teams", "#add-team-btn", "team-form-modal", "name"},
    {Blogger, "/bloggers", "#add-blogger-btn", "blogger-form-modal", "display_name"},
    {Comment, "/comments", "#add-comment-btn", "comment-form-modal", "content"}
  ]

  setup %{conn: conn} do
    SiteState.clear()
    :persistent_term.put(:mishka_installed, true)
    on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

    n = System.unique_integer([:positive])
    home = create_site!(name: "localhost", host: "localhost", active: true, master: true)
    site = create_site!(name: "Windows #{n}", host: "windows-#{n}.localhost", active: true)

    for site <- [home, site],
        do: site |> Map.take([:id, :name, :host, :priority, :active, :master]) |> SiteState.save()

    {:ok,
     conn: conn,
     site: site,
     admin:
       create_user_with_permissions!(["*"], email: "windows-#{n}@example.com", site_id: site.id),
     master: create_user_with_permissions!(["*"], email: "windows-master-#{n}@example.com")}
  end

  defp visit(ctx, path), do: visit(ctx.conn, ctx.admin, ctx.site.host, path)

  defp visit(conn, user, host, path) do
    {:ok, view, _html} =
      conn
      |> Map.put(:host, host)
      |> Map.update!(:req_headers, &[{"host", host} | List.keydelete(&1, "host", 0)])
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(user)
      |> live(@dashboard <> path)

    render_async(view, @await)
    view
  end

  defp press(view, selector) do
    view |> element(selector) |> render_click()
    render_async(view, @await)
    view
  end

  defp type(view, resource, field, value) do
    view
    |> form(form(resource), %{"form" => %{field => value}})
    |> render_change(%{"_target" => ["form", field]})

    render_async(view, @await)
    view
  end

  defp escape(view, window) do
    view |> element("##{window}-panel") |> render_keydown(%{"key" => "Escape"})
    render(view)
    view
  end

  defp form(resource), do: "##{FormInfo.component_id(resource)}-form"
  defp close_button(window), do: "##{window}-close"

  defp cancel(view, window) do
    view |> element(~s(##{window} [phx-click*='"event":"cancel"'])) |> render_click()
    render_async(view, @await)
    render(view)
    view
  end

  defp typed(view, resource, field) do
    box = "#{form(resource)} [name='form[#{field}]']"
    html = view |> element(box) |> render() |> LazyHTML.from_fragment()

    case LazyHTML.attribute(html, "value") do
      [value] -> value
      [] -> html |> LazyHTML.text() |> String.trim()
    end
  end

  # Hiding a window is JS the page pushes over the `gervaz:exec-js` bridge; it starts by letting the
  # presses through, which showing one does not.
  defp assert_hides(view, window),
    do:
      assert_push_event(view, "gervaz:exec-js", %{target: ^window, js: "[[\"add_class\"" <> _js})

  defp refute_hides(view, window),
    do:
      refute_push_event(
        view,
        "gervaz:exec-js",
        %{target: ^window, js: "[[\"add_class\"" <> _js},
        0
      )

  for {resource, path, add, window, field} <- @pages do
    describe "the add window of #{path}" do
      @resource resource
      @path path
      @add add
      @window window
      @field field

      test "closes at once while nothing is typed", ctx do
        view = ctx |> visit(@path) |> press(@add) |> press(close_button(@window))

        refute has_element?(view, @question)
        assert_hides(view, @window)

        view |> press(@add) |> escape(@window)

        refute has_element?(view, @question)
        assert_hides(view, @window)
      end

      test "asks before what was typed is lost, by the close button and by Escape", ctx do
        view = ctx |> visit(@path) |> press(@add) |> type(@resource, @field, "Half typed")

        press(view, close_button(@window))
        assert has_element?(view, @question, "Discard your changes?")

        press(view, "#{@question} [phx-click=question_cancel]")
        refute has_element?(view, @question)
        assert typed(view, @resource, @field) == "Half typed"

        escape(view, @window)
        assert has_element?(view, @question, "Discard your changes?")
        refute_hides(view, @window)

        view |> element(@question) |> render_submit()
        refute has_element?(view, @question)
        assert_hides(view, @window)

        press(view, @add)
        assert typed(view, @resource, @field) == ""
      end

      test "its Cancel closes at once while nothing is typed, and asks once something is", ctx do
        view = ctx |> visit(@path) |> press(@add) |> cancel(@window)

        refute has_element?(view, @question)
        assert_hides(view, @window)

        view |> press(@add) |> type(@resource, @field, "Half typed") |> cancel(@window)

        assert has_element?(view, @question, "Discard your changes?")
        refute_hides(view, @window)

        press(view, "#{@question} [phx-click=question_cancel]")
        assert typed(view, @resource, @field) == "Half typed"

        cancel(view, @window)
        view |> element(@question) |> render_submit()
        render(view)
        refute has_element?(view, @question)
        assert_hides(view, @window)

        press(view, @add)
        assert typed(view, @resource, @field) == ""
      end
    end
  end

  test "a master is asked as a site's admin is", ctx do
    view =
      ctx.conn
      |> visit(ctx.master, "localhost", "/posts")
      |> press("#add-post-btn")
      |> type(BlogPost, "title", "Half typed")
      |> escape("blog-post-form-modal")

    assert has_element?(view, @question, "Discard your changes?")
  end

  test "a picture chosen for a post is asked about", ctx do
    view = ctx |> visit("/posts") |> press("#add-post-btn")
    picture = "#{form(BlogPost)} [name='form[featured_image_url]']"
    assert has_element?(view, picture)

    view
    |> type(BlogPost, "featured_image_url", "/uploads/media/cover.png")
    |> press(close_button("blog-post-form-modal"))

    assert has_element?(view, @question, "Discard your changes?")
  end

  test "an edit is asked about, and opens again as it was saved", ctx do
    tag = create_blog_tag!(site_id: ctx.site.id, name: "Saved")
    edit = ~s([phx-click*="#{tag.id}"][phx-click*='"event":"edit"'])

    view =
      ctx
      |> visit("/tags")
      |> press(edit)
      |> type(Tag, "name", "Renamed")
      |> press(close_button("blog-tag-form-modal"))

    view |> element(@question) |> render_submit()
    press(view, edit)

    assert typed(view, Tag, "name") == "Saved"
  end

  test "Cancel of an edit asks, and it opens again as it was saved", ctx do
    tag = create_blog_tag!(site_id: ctx.site.id, name: "Saved")
    edit = ~s([phx-click*="#{tag.id}"][phx-click*='"event":"edit"'])

    view =
      ctx
      |> visit("/tags")
      |> press(edit)
      |> type(Tag, "name", "Renamed")
      |> cancel("blog-tag-form-modal")

    assert has_element?(view, @question, "Discard your changes?")

    view |> element(@question) |> render_submit()
    press(view, edit)

    assert typed(view, Tag, "name") == "Saved"
  end

  test "the window of a collection's language asks too", ctx do
    collection = create_collection!(site_id: ctx.site.id, name: "Saved")
    view = visit(ctx, "/collections")
    render_click(view, "show_edition", %{"id" => collection.id})

    # The page reads the edition, and only then the form it draws reads its record.
    render_async(view, @await)
    render_async(view, @await)

    view
    |> form("#collection-edition-form-#{collection.id}-form", %{"form" => %{"name" => "Renamed"}})
    |> render_change(%{"_target" => ["form", "name"]})

    escape(view, "collection-edition-modal")
    assert has_element?(view, @question, "Discard your changes?")

    press(view, "#{@question} [phx-click=question_cancel]")
    cancel(view, "collection-edition-modal")
    assert has_element?(view, @question, "Discard your changes?")

    view |> element(@question) |> render_submit()
    assert_hides(view, "collection-edition-modal")
  end

  describe "leaving the page" do
    test "the guard is armed only while the form holds changes and nothing is asked", ctx do
      view = ctx |> visit("/tags") |> press("#add-tag-btn")
      assert has_element?(view, "#blog-leave-guard[phx-hook=PbLeaveGuard][data-armed=false]")

      type(view, Tag, "name", "Half typed")
      assert has_element?(view, "#blog-leave-guard[data-armed=true]")

      press(view, close_button("blog-tag-form-modal"))
      assert has_element?(view, "#blog-leave-guard[data-armed=false][data-asking=true]")
    end

    test "a link asks first, and is opened by Discard", ctx do
      view =
        ctx |> visit("/tags") |> press("#add-tag-btn") |> type(Tag, "name", "Half typed")

      view |> element("#blog-leave-guard") |> render_hook("leaving", %{"to" => @dashboard})
      assert has_element?(view, @question, "Discard your changes?")

      view |> element(@question) |> render_submit()
      assert_redirect(view, @dashboard)
    end

    test "the browser's Back is taken by Discard", ctx do
      view =
        ctx |> visit("/tags") |> press("#add-tag-btn") |> type(Tag, "name", "Half typed")

      back = %{"to" => @dashboard, "step" => true, "patch" => false}
      view |> element("#blog-leave-guard") |> render_hook("leaving", back)
      refute_push_event(view, "pb:leave-step", %{}, 0)

      view |> element(@question) |> render_submit()
      assert_push_event(view, "pb:leave-step", %{})
    end

    test "with nothing typed it goes at once", ctx do
      view = visit(ctx, "/tags")
      view |> element("#blog-leave-guard") |> render_hook("leaving", %{"to" => @dashboard})

      assert_redirect(view, @dashboard)
    end

    test "an address of another site is not opened", ctx do
      view = visit(ctx, "/tags")

      for to <- ["//evil.com", "/\\evil.com", "https://evil.com"],
          do: view |> element("#blog-leave-guard") |> render_hook("leaving", %{"to" => to})

      assert has_element?(view, "#add-tag-btn")
    end
  end
end
