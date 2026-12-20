# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Plugins.KnowledgeSourcesTest do
  @moduledoc """
  Why a search of the blog's posts through Mishka Automation's Knowledge
  (`MishkaBlog.Plugins.KnowledgeSources`) answers no more than a visitor of the site's pages reads:
  the source names a read that exists with the fields it reads, the system's read of it (what
  Knowledge indexes) holds no draft, scheduled, archived post or another site's, and the read as
  the reader (what Knowledge asks of every candidate before it answers it) keeps a locked post from
  a reader who may not open it, wildcards included.

  Automation is not a dependency of the blog, so the two reads here are Knowledge's own, written
  out. `async: false`: the site's settings and locks are read from process-global caches.
  """
  use MishkaBlog.DataCase, async: false

  require Ash.Query

  alias MishkaBlog.BlogPost
  alias MishkaBlog.Plugins.KnowledgeSources
  alias MishkaCmsCore.Runtime.States.{SiteState, WebRunTimeMetaDataState}

  @source KnowledgeSources.source()

  # Knowledge's read to index: the system's, one record by its id.
  defp indexed(site, post) do
    BlogPost
    |> Ash.Query.for_read(@source.read, %{}, tenant: site.id, authorize?: false)
    |> Ash.Query.filter(id == ^post.id)
    |> Ash.read_one!()
  end

  # Knowledge's read of the candidates as the reader, one page of them.
  defp readable(site, reader, posts) do
    ids = Enum.map(posts, & &1.id)

    BlogPost
    |> Ash.Query.for_read(@source.read, %{}, actor: reader, tenant: site.id)
    |> Ash.Query.filter(id in ^ids)
    |> Ash.read!(page: [limit: length(ids)])
    |> Map.fetch!(:results)
    |> Enum.map(& &1.id)
    |> Enum.sort()
  end

  defp ids(posts), do: posts |> Enum.map(& &1.id) |> Enum.sort()

  test "names a read of the blog's posts and the fields it reads" do
    assert %{type: :read} = Ash.Resource.Info.action(BlogPost, @source.read)
    assert {:locks, field} = @source.reach

    for name <- [@source.title, field | @source.text],
        do: assert(Ash.Resource.Info.attribute(BlogPost, name), "no attribute #{name}")

    assert Ash.Resource.Info.attribute(BlogPost, field).type == {:array, Ash.Type.String}
    assert Ash.Resource.Info.attribute(BlogPost, :updated_at)
    assert {KnowledgeSources, :url, []} = @source.url
  end

  test "is what the plugin adds to the event, after what was there" do
    assert {:reply, %{maps: [%{key: "other"}, source]}} =
             KnowledgeSources.call(%{modules: [], maps: [%{key: "other"}]})

    assert source == @source
    assert {:reply, %{}} = KnowledgeSources.call(%{})
  end

  describe "a search finds" do
    setup do
      site = create_site!(active: true)
      other = create_site!(active: true)
      post = &create_blog_post!(Keyword.merge([site_id: site.id, language: "en"], &1))

      posts = %{
        published: post.(status: :published),
        draft: post.(status: :draft),
        scheduled:
          post.(status: :scheduled, scheduled_publish_at: DateTime.add(DateTime.utc_now(), 3600)),
        archived: post.(status: :published),
        locked: post.(status: :published, permissions: ["members:read"]),
        elsewhere: create_blog_post!(site_id: other.id, status: :published, language: "en")
      }

      posts.archived
      |> Ash.Changeset.for_destroy(:destroy, %{}, tenant: site.id, authorize?: false)
      |> Ash.destroy!()

      %{site: site, posts: posts}
    end

    test "only the published posts of its site are indexed", %{site: site, posts: posts} do
      assert indexed(site, posts.published).id == posts.published.id
      assert indexed(site, posts.locked).id == posts.locked.id

      for kept <- [:draft, :scheduled, :archived, :elsewhere],
          do: assert(indexed(site, Map.fetch!(posts, kept)) == nil, "#{kept} was indexed")
    end

    test "a locked post only for a reader its lock opens for", %{site: site, posts: posts} do
      candidates = [posts.published, posts.locked, posts.elsewhere]
      member = create_user_with_permissions!(["members:read"], site_id: site.id)
      wide = create_user_with_permissions!(["members:*"], site_id: site.id)
      stranger = create_user_with_permissions!(["staff:read"], site_id: site.id)

      assert readable(site, nil, candidates) == ids([posts.published])
      assert readable(site, stranger, candidates) == ids([posts.published])
      assert readable(site, member, candidates) == ids([posts.published, posts.locked])
      assert readable(site, wide, candidates) == ids([posts.published, posts.locked])
    end

    test "a citation opens the post at its page", %{site: site, posts: posts} do
      :ok = SiteState.save(Map.take(site, [:id, :name, :host, :priority, :active, :master]))

      :ok =
        WebRunTimeMetaDataState.save(%{
          id: Ecto.UUID.generate(),
          site: site.name,
          path: "/:lang/blog/:slug",
          title: "post",
          created_at: DateTime.utc_now(),
          section: "Page",
          priority: 0,
          language: nil,
          record: "blog:post"
        })

      on_exit(fn ->
        WebRunTimeMetaDataState.delete_by_site(site.name)
        SiteState.delete(site.id)
      end)

      assert KnowledgeSources.url(indexed(site, posts.published), site.id) =~
               ~r"^(/en)?/blog/#{posts.published.slug}$"
    end
  end
end
