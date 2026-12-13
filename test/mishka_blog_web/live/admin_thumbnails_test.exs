# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlogWeb.Test.AdminThumbnailsTest do
  @moduledoc """
  The admin lists draw a post's cover and a blogger's or team's avatar from core's picture
  variants (`MishkaCmsCore.Runtime.Media.Derivatives`), never the original upload: `thumb` in the
  56 px post card, `tiny` in the 44 px boxes of the tables. An address that is not a media picture
  of a site (an external one) is drawn as it is, and a record with none draws its glyph.
  """
  use MishkaBlog.ConnCase

  import Phoenix.LiveViewTest
  import MishkaBlog.Test.Factory

  alias MishkaCmsCore.Runtime.Media.Derivatives
  alias MishkaCmsCore.Runtime.States.SiteState

  @await 5_000

  setup %{conn: conn} do
    SiteState.clear()
    :persistent_term.put(:mishka_installed, true)
    on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

    [site, other] = Enum.map(1..2, fn _ -> site!() end)

    admin =
      create_user_with_permissions!(["*"],
        email: "thumbs-#{System.unique_integer([:positive])}@example.com",
        site_id: site.id
      )

    {:ok, conn: conn, site: site, other: other, admin: admin}
  end

  test "post cards draw the thumb variant, an external cover as it is, and none as the glyph",
       ctx do
    cover = media_path(ctx.site, "cover.jpg")
    elsewhere = media_path(ctx.other, "theirs.jpg")

    create_blog_post!(site_id: ctx.site.id, title: "Ours", featured_image_url: cover)

    create_blog_post!(
      site_id: ctx.site.id,
      title: "Outside",
      featured_image_url: "https://example.com/a.jpg"
    )

    create_blog_post!(site_id: ctx.site.id, title: "Bare", featured_image_url: nil)
    create_blog_post!(site_id: ctx.other.id, title: "Theirs", featured_image_url: elsewhere)

    cards = sources(open(ctx, "/admin/dashboard/blog/posts"))

    assert Derivatives.url(cover, :thumb) in cards
    assert "https://example.com/a.jpg" in cards
    refute cover in cards
    refute Enum.any?(cards, &String.contains?(&1, ctx.other.id))

    table = sources(open(ctx, "/admin/dashboard/blog/posts?posts_template=table"))

    assert Derivatives.url(cover, :tiny) in table
    assert "https://example.com/a.jpg" in table
    refute cover in table
  end

  test "bloggers and teams draw the tiny variant of their avatar", ctx do
    avatar = media_path(ctx.site, "face.png")
    logo = media_path(ctx.site, "group.webp")

    create_blogger!(site_id: ctx.site.id, display_name: "Writer", avatar_url: avatar)
    create_team!(site_id: ctx.site.id, name: "Crew", avatar_url: logo)

    create_team!(
      site_id: ctx.other.id,
      name: "Theirs",
      avatar_url: media_path(ctx.other, "x.png")
    )

    bloggers = sources(open(ctx, "/admin/dashboard/blog/bloggers?bloggers_template=table"))
    assert Derivatives.url(avatar, :tiny) in bloggers
    refute avatar in bloggers

    teams = sources(open(ctx, "/admin/dashboard/blog/teams?teams_template=table"))
    assert Derivatives.url(logo, :tiny) in teams
    refute logo in teams
    refute Enum.any?(teams, &String.contains?(&1, ctx.other.id))
  end

  defp site! do
    n = System.unique_integer([:positive])
    site = create_site!(name: "Thumbs #{n}", host: "thumbs-#{n}.localhost", active: true)

    SiteState.save(%{
      id: site.id,
      name: site.name,
      host: site.host,
      priority: site.priority,
      active: site.active,
      master: site.master
    })

    site
  end

  defp media_path(site, file), do: "/uploads/#{site.id}/media/blog/#{file}"

  defp sources(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("img[src]")
    |> LazyHTML.attribute("src")
  end

  defp open(ctx, path) do
    {:ok, view, _html} =
      ctx.conn
      |> Map.put(:host, ctx.site.host)
      |> Map.update!(:req_headers, &[{"host", ctx.site.host} | List.keydelete(&1, "host", 0)])
      |> Plug.Test.init_test_session(%{})
      |> AshAuthentication.Plug.Helpers.store_in_session(ctx.admin)
      |> live(path)

    render_async(view, @await)
    view
  end
end
