# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Agent.RegenerateShareCardTest do
  @moduledoc """
  The Regenerate button of a record's Share image field as an action (`:regenerate_share_card` and
  its `:master_` twin on a post, a category, a tag, a blogger and a team), the way an agent reaches
  it through `MishkaBlog.Plugins.AgentActions`: a site's admin draws its own site's cards again
  (a forced look, queued on the share-card queue), a record visitors cannot open shows no card, a
  user without the posts area or another site's admin is refused, and a master runs the twin.
  """
  use MishkaBlog.DataCase, async: false
  use Oban.Testing, repo: MishkaBlog.Repo

  alias MishkaBlog.{Blogger, BlogPost, Collection, Tag, Team}
  alias MishkaCmsCore.Agent.Actions
  alias MishkaCmsCore.Runtime.Workers.ShareCardRefreshWorker

  setup do
    site = create_site!()
    other = create_site!()

    %{
      site: site,
      admin: create_user_with_permissions!(["admin:dashboard:blog:post"], site_id: site.id),
      nobody: create_user_with_permissions!([], site_id: site.id),
      other_admin:
        create_user_with_permissions!(["admin:dashboard:blog:post"], site_id: other.id),
      master: create_user_with_permissions!(["*"])
    }
  end

  defp run(resource, action, id_field, id, actor, opts) do
    resource
    |> Ash.ActionInput.for_action(action, %{id_field => id}, Keyword.put(opts, :actor, actor))
    |> Ash.run_action()
  end

  defp forced_looks,
    do: for(job <- all_enqueued(worker: ShareCardRefreshWorker), job.args["force"], do: job.args)

  defp records(site) do
    [
      {BlogPost, :post_id, create_blog_post!(site_id: site.id, status: :published, slug: "p")},
      {Collection, :collection_id,
       create_collection!(site_id: site.id, status: :active, slug: "c")},
      {Tag, :tag_id, create_blog_tag!(site_id: site.id, slug: "t")},
      {Blogger, :blogger_id, create_blogger!(site_id: site.id, slug: "b")},
      {Team, :team_id, create_team!(site_id: site.id, status: :active, slug: "k")}
    ]
  end

  test "is a tool of every record it belongs to, one pair of twins each" do
    tools = Map.new(Actions.actions(MishkaBlog.Plugins.AgentActions), &{&1.name, &1})

    for resource <- ~w(blog_post collection tag blogger team) do
      assert %{action: :regenerate_share_card, master_action: :master_regenerate_share_card} =
               tools["blog:#{resource}:regenerate_share_card"]
    end
  end

  describe "a site's admin" do
    test "draws the card of each of its records again, as a forced look", ctx do
      for {resource, field, record} <- records(ctx.site) do
        assert {:ok, %{queued: true, card: "blog:" <> _kind}} =
                 run(resource, :regenerate_share_card, field, record.id, ctx.admin,
                   tenant: ctx.site.id
                 )
      end

      assert length(forced_looks()) == 5
    end

    test "is told a draft post shows no card, and nothing is queued", ctx do
      draft = create_blog_post!(site_id: ctx.site.id, status: :draft)

      assert {:error, %Ash.Error.Invalid{}} =
               run(BlogPost, :regenerate_share_card, :post_id, draft.id, ctx.admin,
                 tenant: ctx.site.id
               )

      assert forced_looks() == []
    end

    test "is refused another site's record and the master twin", ctx do
      other = create_site!()
      post = create_blog_post!(site_id: other.id, status: :published)

      assert {:error, _refused} =
               run(BlogPost, :regenerate_share_card, :post_id, post.id, ctx.admin,
                 tenant: other.id
               )

      assert {:error, _refused} =
               run(BlogPost, :master_regenerate_share_card, :post_id, post.id, ctx.admin, [])

      assert forced_looks() == []
    end
  end

  test "a user without the posts area, and another site's admin, are refused", ctx do
    post = create_blog_post!(site_id: ctx.site.id, status: :published)

    for actor <- [ctx.nobody, ctx.other_admin] do
      assert {:error, _refused} =
               run(BlogPost, :regenerate_share_card, :post_id, post.id, actor,
                 tenant: ctx.site.id
               )
    end

    assert forced_looks() == []
  end

  describe "a master" do
    test "draws any site's card again through the master twin", ctx do
      post = create_blog_post!(site_id: ctx.site.id, status: :published, slug: "m")

      assert {:ok, %{queued: true, card: "blog:post"}} =
               run(BlogPost, :master_regenerate_share_card, :post_id, post.id, ctx.master, [])

      assert [%{"site_id" => site_id}] = forced_looks()
      assert site_id == ctx.site.id
    end

    test "is refused the master twin with a tenant", ctx do
      post = create_blog_post!(site_id: ctx.site.id, status: :published)

      assert {:error, _refused} =
               run(BlogPost, :master_regenerate_share_card, :post_id, post.id, ctx.master,
                 tenant: ctx.site.id
               )
    end
  end
end
