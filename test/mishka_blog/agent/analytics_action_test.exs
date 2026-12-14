# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Agent.AnalyticsActionTest do
  @moduledoc """
  The blog analytics numbers as an action (`MishkaBlog.PostViewDaily`'s `:analytics` and
  `:master_analytics`), the way an agent reaches them through `MishkaBlog.Plugins.AgentActions`: a
  site's admin reads its own site and is refused another's, a user without the posts area is
  refused, and a master reads every site through the master twin or one site through the tenant
  action.

  `async: false`: the `blog:analytics:panel` probe and the `agent:actions` plugin are registered on
  process-global events.
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaBlog.PostViewDaily
  alias MishkaBlog.Test.Plugins.BlogAnalyticsPanelProbe
  alias MishkaCmsCore.Agent.Actions

  setup do
    site_a = create_site!()
    site_b = create_site!()

    post_a = create_blog_post!(site_id: site_a.id, status: :published)
    post_b = create_blog_post!(site_id: site_b.id, status: :published)
    create_post_views!(post: post_a, views: 3, unique_readers: 2)
    create_post_views!(post: post_b, views: 5, unique_readers: 4)
    create_comment!(site_id: site_a.id, post_id: post_a.id)

    %{
      site_a: site_a,
      site_b: site_b,
      post_a: post_a,
      admin_a:
        create_user_with_permissions!(
          ["admin:dashboard:blog:post", "admin:dashboard:blog:comment"],
          site_id: site_a.id
        ),
      editor_a: create_user_with_permissions!(["admin:dashboard:blog:post"], site_id: site_a.id),
      nobody_a: create_user_with_permissions!([], site_id: site_a.id),
      master: create_user_with_permissions!(["*"])
    }
  end

  defp run(action, actor, opts \\ [], args \\ %{panel: :overview, days: 7}) do
    PostViewDaily
    |> Ash.ActionInput.for_action(action, args, Keyword.put(opts, :actor, actor))
    |> Ash.run_action()
  end

  describe "a site's admin" do
    test "reads its own site's numbers and none of another site's", ctx do
      assert {:ok, overview} = run(:analytics, ctx.admin_a, tenant: ctx.site_a.id)

      assert overview.views_window == 3
      assert overview.visitors == 2
      assert overview.comments_window == 1
    end

    test "is refused another site's numbers", ctx do
      assert {:error, %Ash.Error.Forbidden{}} =
               run(:analytics, ctx.admin_a, tenant: ctx.site_b.id)
    end

    test "is refused the master twin", ctx do
      assert {:error, _refused} = run(:master_analytics, ctx.admin_a)
    end

    test "with no tenant is refused", ctx do
      assert {:error, _refused} = run(:analytics, ctx.admin_a)
    end

    test "without the comment area reads no comment figure", ctx do
      assert {:ok, overview} = run(:analytics, ctx.editor_a, tenant: ctx.site_a.id)

      assert overview.views_window == 3
      assert overview.comments_window == nil
      assert overview.engagement_rate == nil
    end
  end

  test "a user without the posts area is refused", ctx do
    assert {:error, %Ash.Error.Forbidden{}} =
             run(:analytics, ctx.nobody_a, tenant: ctx.site_a.id)
  end

  describe "a master" do
    test "reads every site at once through the master twin", ctx do
      assert {:ok, overview} = run(:master_analytics, ctx.master)

      assert overview.views_window >= 8
    end

    test "reads one site alone through the tenant action", ctx do
      assert {:ok, overview} = run(:analytics, ctx.master, tenant: ctx.site_b.id)

      assert overview.views_window == 5
      assert overview.comments_window == 0
    end

    test "is refused the master twin with a tenant", ctx do
      assert {:error, _refused} = run(:master_analytics, ctx.master, tenant: ctx.site_a.id)
    end
  end

  test "a filter of the page narrows the numbers to its posts, as there", ctx do
    counted = create_collection!(site_id: ctx.site_a.id, name: "Counted")
    other = create_collection!(site_id: ctx.site_a.id, name: "Other")
    create_post_collection!(post_id: ctx.post_a.id, collection_id: counted.id)
    on_site_a = [tenant: ctx.site_a.id]

    assert {:ok, %{top: [%{name: "Counted", views: 3}]}} =
             run(:analytics, ctx.admin_a, on_site_a, %{panel: :categories, days: 7})

    assert {:ok, %{views_window: 3}} =
             run(:analytics, ctx.admin_a, on_site_a, %{
               panel: :overview,
               filters: %{"category" => counted.id}
             })

    assert {:ok, %{views_window: 0}} =
             run(:analytics, ctx.admin_a, on_site_a, %{
               panel: :overview,
               filters: %{"category" => other.id}
             })
  end

  test "only a panel and a window the page offers are taken", ctx do
    assert {:error, %Ash.Error.Invalid{}} =
             run(:analytics, ctx.admin_a, [tenant: ctx.site_a.id], %{panel: :anything})

    assert {:error, %Ash.Error.Invalid{}} =
             run(:analytics, ctx.admin_a, [tenant: ctx.site_a.id], %{panel: :overview, days: 14})
  end

  test "the panel's plugins change its data, as on the page", ctx do
    register_plugin!(BlogAnalyticsPanelProbe)

    assert {:ok, %{views_total: 4242}} = run(:analytics, ctx.admin_a, tenant: ctx.site_a.id)
  end

  test "the agent:actions event names the action with its master twin" do
    register_plugin!(MishkaBlog.Plugins.AgentActions)

    assert %{
             resource: PostViewDaily,
             action: :analytics,
             master_action: :master_analytics,
             open_to: :staff,
             group: "content"
           } = Actions.lookup("blog:post_view_daily:analytics")
  end
end
