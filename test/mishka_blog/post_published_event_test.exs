# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.PostPublishedEventTest do
  @moduledoc """
  A post that becomes published fires `blog:post:published` once its write is committed, and a
  post saved while already published fires nothing (`MishkaBlog.Resources.Changes.PublishLifecycle`).
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaBlog.BlogPost
  alias MishkaBlog.Test.Plugins.BlogPostPublishedProbe
  alias MishkaInstaller.Event.{Event, EventHandler}

  setup do
    Process.register(self(), :__blog_hook_probe__)

    {:ok, _} =
      Event.write(%{
        name: BlogPostPublishedProbe,
        event: "blog:post:published",
        extension: :mishka_installer,
        status: :started
      })

    :ok = EventHandler.do_compile("blog:post:published", :start, false)
    on_exit(fn -> Event.unregister(:name, BlogPostPublishedProbe, false) end)

    site = create_site!()
    %{site: site, post: create_blog_post!(site_id: site.id, status: :draft)}
  end

  test "publishing a draft fires it once, with the post and its site", %{site: site, post: post} do
    published =
      post
      |> Ash.Changeset.for_update(:publish, %{}, tenant: site.id, authorize?: false)
      |> Ash.update!()

    post_id = post.id
    site_id = site.id
    assert_receive {:blog_post_published, ^post_id, ^site_id}

    published
    |> Ash.Changeset.for_update(:update, %{title: "Still published"},
      tenant: site.id,
      authorize?: false
    )
    |> Ash.update!()

    refute_received {:blog_post_published, ^post_id, _site_id}
  end

  test "a draft saved as a draft fires nothing", %{site: site, post: post} do
    post
    |> Ash.Changeset.for_update(:update, %{title: "Still a draft"},
      tenant: site.id,
      authorize?: false
    )
    |> Ash.update!()

    refute_received {:blog_post_published, _post_id, _site_id}
  end

  test "a post created as published fires it", %{site: site} do
    post = create_blog_post!(site_id: site.id, status: :published)

    post_id = post.id
    assert_receive {:blog_post_published, ^post_id, _site_id}
  end

  describe "each way a post becomes published fires it once" do
    setup %{post: post} do
      master = create_user_with_permissions!(["*"])

      %{
        master: master,
        unscoped: Ash.get!(BlogPost, post.id, action: :master_get, actor: master)
      }
    end

    test "a master publishes a draft of the site", ctx do
      %{site: site, post: post, master: master, unscoped: unscoped} = ctx

      unscoped |> Ash.Changeset.for_update(:master_publish, %{}, actor: master) |> Ash.update!()

      assert fired() == [{post.id, site.id}]
    end

    test "an update saves a draft as published", %{site: site, post: post} do
      post
      |> Ash.Changeset.for_update(:update, %{status: :published},
        tenant: site.id,
        authorize?: false
      )
      |> Ash.update!()

      assert fired() == [{post.id, site.id}]
    end

    test "a master's update saves a draft as published", ctx do
      %{site: site, post: post, master: master, unscoped: unscoped} = ctx

      unscoped
      |> Ash.Changeset.for_update(:master_update, %{status: :published}, actor: master)
      |> Ash.update!()

      assert fired() == [{post.id, site.id}]
    end
  end

  # The probe runs in the writer, so once the write has returned its messages are all here.
  defp fired do
    receive do
      {:blog_post_published, post_id, site_id} -> [{post_id, site_id} | fired()]
    after
      0 -> []
    end
  end
end
