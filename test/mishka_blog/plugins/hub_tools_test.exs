# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Plugins.HubToolsTest do
  @moduledoc """
  Why a stranger with no sign-in reads no more of the blog than a visitor of its pages
  (`MishkaBlog.Plugins.HubTools`): each declaration holds what
  the CMS hub asks of a tool a stranger may call (a read that is not `multitenancy :bypass`, a
  filter that does not name the actor, at least one field, each a public one), and a read made
  the way the hub makes it for nobody (no actor, the site as tenant, `authorize?: true`) answers
  only what a visitor of the site's pages reads: a published post and never a draft, a scheduled,
  an archived or a locked one, nor another site's.

  The hub is not a dependency of the blog, so the read here is the hub's own, written out.

  `async: false`: the site's settings and locks are read from process-global caches.
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaBlog.{BlogPost, Collection, Tag}
  alias MishkaBlog.Plugins.HubTools
  alias MishkaCmsCore.Runtime.States.{SiteState, WebRunTimeMetaDataState}

  @nobody %{shared: %{hub: %{open: true, client_id: nil, read_only: true, approved: false}}}

  # The read the hub runs for a stranger: no actor, the site, its own context, the open fields
  # selected when they are attributes and loaded when they are calculations.
  defp as_nobody(tool, site, named, args \\ %{}) do
    {attributes, loaded} =
      Enum.split_with(tool.open_fields, &Ash.Resource.Info.attribute(tool.resource, &1))

    tool.resource
    |> Ash.Query.new()
    |> Ash.Query.select(attributes)
    |> Ash.Query.load(loaded)
    |> Ash.Query.for_read(tool.action, args,
      actor: nil,
      tenant: site.id,
      authorize?: true,
      context: @nobody
    )
    |> Ash.Query.do_filter(named)
  end

  defp list(name, site, args \\ %{}) do
    tool = tool!(name)

    case Ash.read!(as_nobody(tool, site, [], args), page: [limit: 20, offset: 0]) do
      %{results: rows} -> rows
      rows -> rows
    end
  end

  defp one(name, site, slug), do: Ash.read_one!(as_nobody(tool!(name), site, slug: slug))

  defp tool!(name), do: Enum.find(HubTools.tools(), &(&1.name == name)) || flunk(name)

  defp ids(rows), do: rows |> Enum.map(& &1.id) |> Enum.sort()

  defp archive!(record, site) do
    record
    |> Ash.Changeset.for_destroy(:destroy, %{}, tenant: site.id, authorize?: false)
    |> Ash.destroy!()
  end

  describe "each declaration" do
    test "is a read the hub may open to anyone, with only public fields" do
      for tool <- HubTools.tools() do
        action = Ash.Resource.Info.action(tool.resource, tool.action)

        assert match?(%{type: :read}, action), tool.name
        refute Map.get(action, :multitenancy) == :bypass, tool.name
        refute Ash.Expr.template_references_actor?(action.filter), tool.name
        assert tool.open_to == :anyone
        assert tool.open_fields != [], tool.name
        assert tool.name =~ ~r/^[a-z0-9_]+([:.][a-z0-9_]+)+$/

        for field <- tool.get_by do
          assert Ash.Resource.Info.public_attribute(tool.resource, field),
                 "#{tool.name} names #{field}, which is not a public attribute"
        end

        for field <- tool.open_fields do
          assert Ash.Resource.Info.public_field(tool.resource, field),
                 "#{tool.name} names #{field}, which is not a public field"
        end

        public_args = for %{public?: true, name: name} <- action.arguments, do: name
        assert tool.open_args -- public_args == [], tool.name
      end
    end

    test "the lists take a language a stranger may send, the reads of one record none" do
      for tool <- HubTools.tools() do
        expected = if String.ends_with?(tool.name, "public_list"), do: [:language], else: []
        assert tool.open_args == expected, tool.name
      end
    end

    test "never hands out a post's lock, status or schema" do
      for tool <- HubTools.tools(), tool.resource == BlogPost do
        assert tool.open_fields -- [:permissions, :status, :schema, :content_components] ==
                 tool.open_fields
      end
    end

    test "is what the plugin adds to the event, after what was there" do
      {:reply, %{tools: tools}} = HubTools.call(%{tools: [%{name: "other.tool"}]})
      assert [%{name: "other.tool"} | rest] = tools
      assert rest == HubTools.tools()
      assert {:reply, %{}} = HubTools.call(%{})
    end
  end

  describe "a stranger reads" do
    setup do
      site = create_site!(active: true)
      other = create_site!(active: true)

      posts = %{
        published: create_blog_post!(site_id: site.id, status: :published, language: "en"),
        draft: create_blog_post!(site_id: site.id, status: :draft, language: "en"),
        scheduled:
          create_blog_post!(
            site_id: site.id,
            status: :scheduled,
            scheduled_publish_at: DateTime.add(DateTime.utc_now(), 3600),
            language: "en"
          ),
        archived: create_blog_post!(site_id: site.id, status: :published, language: "en"),
        locked:
          create_blog_post!(
            site_id: site.id,
            status: :published,
            language: "en",
            permissions: ["members:read"]
          ),
        elsewhere: create_blog_post!(site_id: other.id, status: :published, language: "en")
      }

      archive!(posts.archived, site)
      %{site: site, other: other, posts: posts}
    end

    test "the published posts only", %{site: site, posts: posts} do
      assert ids(list("blog:blog_post:public_list", site)) == [posts.published.id]
    end

    test "one published post by its slug, and nothing for any other", ctx do
      %{site: site, posts: posts} = ctx
      assert %BlogPost{id: id} = one("blog:blog_post:public_get", site, posts.published.slug)
      assert id == posts.published.id

      for kept <- [:draft, :scheduled, :archived, :locked, :elsewhere] do
        assert one("blog:blog_post:public_get", site, Map.fetch!(posts, kept).slug) == nil,
               "#{kept} was found"
      end
    end

    test "only the fields it names, and the id", %{site: site, posts: posts} do
      [post] = list("blog:blog_post:public_list", site)
      assert %Ash.NotLoaded{} = post.permissions
      assert %Ash.NotLoaded{} = post.status
      assert {post.id, post.title} == {posts.published.id, posts.published.title}
    end

    test "a post's whole address, at the site's post page", %{site: site, posts: posts} do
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

      [post] = list("blog:blog_post:public_list", site)
      assert post.url =~ ~r"^https?://#{site.host}(:\d+)?/blog/#{posts.published.slug}$"
    end

    test "the active categories and the tags of its site only", %{site: site, other: other} do
      active = create_collection!(site_id: site.id, status: :active)
      _draft = create_collection!(site_id: site.id, status: :draft)
      locked = create_collection!(site_id: site.id, status: :active, permissions: ["x:read"])
      _elsewhere = create_collection!(site_id: other.id, status: :active)

      assert ids(list("blog:collection:public_list", site)) == [active.id]
      assert one("blog:collection:public_get", site, locked.slug) == nil
      assert %Collection{} = one("blog:collection:public_get", site, active.slug)

      tag = create_blog_tag!(site_id: site.id)
      gone = create_blog_tag!(site_id: site.id)
      archive!(gone, site)
      _elsewhere = create_blog_tag!(site_id: other.id)

      assert ids(list("blog:tag:public_list", site)) == [tag.id]
      assert %Tag{} = one("blog:tag:public_get", site, tag.slug)
      assert one("blog:tag:public_get", site, gone.slug) == nil
    end
  end

  describe "a stranger picks the language of a list" do
    setup do
      site = create_site!(active: true)
      %{site: site}
    end

    test "the posts of that language only, and every language with none given", %{site: site} do
      en = create_blog_post!(site_id: site.id, status: :published, language: "en")
      de = create_blog_post!(site_id: site.id, status: :published, language: "de")
      draft = create_blog_post!(site_id: site.id, status: :draft, language: "de")

      assert ids(list("blog:blog_post:public_list", site, %{language: "de"})) == [de.id]
      assert ids(list("blog:blog_post:public_list", site, %{language: "en"})) == [en.id]
      assert ids(list("blog:blog_post:public_list", site)) == ids([en, de])
      assert list("blog:blog_post:public_list", site, %{language: "fr"}) == []
      refute draft.id in ids(list("blog:blog_post:public_list", site, %{language: "de"}))
    end

    test "the categories and the tags of that language only", %{site: site} do
      en = create_collection!(site_id: site.id, status: :active, language: "en")
      de = create_collection!(site_id: site.id, status: :active, language: "de")
      en_tag = create_blog_tag!(site_id: site.id, language: "en")
      de_tag = create_blog_tag!(site_id: site.id, language: "de")

      assert ids(list("blog:collection:public_list", site, %{language: "de"})) == [de.id]
      assert ids(list("blog:collection:public_list", site)) == ids([en, de])
      assert ids(list("blog:tag:public_list", site, %{language: "de"})) == [de_tag.id]
      assert ids(list("blog:tag:public_list", site, %{language: "en"})) == [en_tag.id]
      assert ids(list("blog:tag:public_list", site)) == ids([en_tag, de_tag])
    end
  end
end
