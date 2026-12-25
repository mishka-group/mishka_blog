# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.BeforePublishTest do
  @moduledoc """
  Every write that would publish a post asks `blog:post:before_publish` first, with its changeset, and
  a plugin's refusal leaves the post as it was (`MishkaBlog.Resources.Changes.PublishLifecycle`).
  """
  use MishkaBlog.DataCase, async: false

  import ExUnit.CaptureLog

  require Ash.Query

  alias MishkaBlog.BlogPost
  alias MishkaBlog.Test.Plugins.BlogPostBeforePublishProbe, as: Probe
  alias MishkaInstaller.Event.{Event, EventHandler}

  @event "blog:post:before_publish"
  @cannot_say "This cannot be published now: an extension that checks it is not running. Try again soon."

  setup do
    site = create_site!()
    %{site: site}
  end

  defp listening(_ctx) do
    Process.register(self(), :__blog_before_publish__)

    {:ok, _} =
      Event.write(%{
        name: Probe,
        event: @event,
        extension: :mishka_installer,
        status: :started
      })

    :ok = EventHandler.do_compile(@event, :start, false)
    on_exit(fn -> Event.unregister(:name, Probe, false) end)
  end

  defp draft!(site, title), do: create_blog_post!(site_id: site.id, status: :draft, title: title)

  defp status(post),
    do: Ash.get!(BlogPost, post.id, tenant: post.site_id, authorize?: false).status

  defp publish(post, action, opts),
    do: post |> Ash.Changeset.for_update(action, %{}, opts) |> Ash.update()

  describe "a plugin that refuses" do
    setup :listening

    test "is asked by the button, with the post's site and who pressed", %{site: site} do
      person = create_user!(site_id: site.id)
      post = draft!(site, "A refused word")

      assert {:error, %Ash.Error.Invalid{errors: [error]}} =
               publish(post, :publish, tenant: site.id, actor: person, authorize?: false)

      assert %{field: :title, message: "This word may not be published."} = error
      assert_received {:asked, "A refused word", %{site_id: site_id, actor: %{id: actor_id}}}
      assert {site_id, actor_id} == {site.id, person.id}
      assert status(post) == :draft
    end

    test "is asked by a master's button, where no tenant is set", %{site: site} do
      post = draft!(site, "A refused word")

      assert {:error, %Ash.Error.Invalid{}} = publish(post, :master_publish, authorize?: false)
      assert_received {:asked, "A refused word", %{site_id: site_id}}
      assert site_id == site.id
      assert status(post) == :draft
    end

    test "is asked by a post saved and a post created as published, with the new words",
         %{site: site} do
      post = draft!(site, "A fine word")
      opts = [tenant: site.id, authorize?: false]

      assert {:error, %Ash.Error.Invalid{}} =
               post
               |> Ash.Changeset.for_update(
                 :update,
                 %{title: "Now refused", status: :published},
                 opts
               )
               |> Ash.update()

      assert_received {:asked, "Now refused", _meta}
      assert status(post) == :draft

      assert_raise Ash.Error.Invalid, fn ->
        create_blog_post!(site_id: site.id, status: :published, title: "Born refused")
      end
    end

    test "is not asked by a draft saved as a draft, nor by a live post saved again", %{site: site} do
      live = create_blog_post!(site_id: site.id, status: :published, title: "Live")
      assert_received {:asked, "Live", _meta}

      for post <- [draft!(site, "Still a draft"), live] do
        post
        |> Ash.Changeset.for_update(:update, %{excerpt: "New"},
          tenant: site.id,
          authorize?: false
        )
        |> Ash.update!()
      end

      refute_received {:asked, _title, _meta}
    end

    test "answers each post of a bulk publish on its own", %{site: site} do
      titles = ["One", "Two refused", "Three"]
      ids = for title <- titles, do: draft!(site, title).id

      result =
        BlogPost
        |> Ash.Query.filter(id in ^ids)
        |> Ash.bulk_update(:publish, %{},
          tenant: site.id,
          authorize?: false,
          strategy: [:stream],
          rollback_on_error?: false,
          return_errors?: true
        )

      assert %Ash.BulkResult{error_count: 1} = result

      assert %{"One" => :published, "Two refused" => :draft, "Three" => :published} ==
               BlogPost
               |> Ash.Query.filter(id in ^ids)
               |> Ash.read!(tenant: site.id, authorize?: false)
               |> Map.new(&{to_string(&1.title), &1.status})

      for title <- titles, do: assert_received({:asked, ^title, _meta})
    end
  end

  describe "a plugin that cannot say" do
    setup :listening

    test "refuses the publish when it raises, with a sentence and no exception's text",
         %{site: site} do
      assert publish_refused(site) == @cannot_say
    end

    test "refuses the publish while its module is not loaded", %{site: site} do
      missing = Module.concat(__MODULE__, "Missing")

      {:ok, _} =
        Event.write(%{
          name: missing,
          event: @event,
          extension: :mishka_installer,
          status: :started
        })

      on_exit(fn -> Event.unregister(:name, missing, false) end)
      capture_log(fn -> :ok = EventHandler.do_compile(@event, :start, false) end)

      assert publish_refused(site) == @cannot_say
      refute_received {:asked, _title, _meta}
    end

    defp publish_refused(site) do
      post = draft!(site, "A broken word")

      {result, _log} =
        with_log(fn -> publish(post, :publish, tenant: site.id, authorize?: false) end)

      assert {:error, %Ash.Error.Invalid{errors: [%{message: message}]}} = result
      assert status(post) == :draft
      message
    end
  end

  test "with nobody listening a publish asks nothing and runs the queries it ran", %{site: site} do
    assert MishkaInstaller.Event.Hook.call(@event, :as_it_came) == :as_it_came

    post = draft!(site, "Refused only while a plugin listens")

    assert {:ok, %{status: :published}} =
             publish(post, :publish, tenant: site.id, authorize?: false)
  end
end
