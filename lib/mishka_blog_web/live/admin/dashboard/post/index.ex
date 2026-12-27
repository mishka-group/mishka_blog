# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlogWeb.Live.Admin.Dashboard.Post.Index do
  @moduledoc """
  The blog posts list: a Gervaz table drawn as `MishkaBlogWeb.Templates.PostCard`, its create/edit
  form, and the version history of one post.

  The page itself is thin — it decodes the URL state, forwards PubSub broadcasts into the table
  component, opens the form modal for a language chip, and closes it over the `gervaz:exec-js`
  bridge. The only feature it owns is the version history, which is read a page at a time off the
  render and shown in a modal beside the form's, the same way
  `MishkaBlogWeb.Live.Admin.Dashboard.Collection.Index` shows a collection's.

  `?post=<id>` in the address opens that post in the form, once: a filter or a page of the table
  keeps the form as it is. A post the person may not read, or one that is gone, opens nothing and
  says so.

  Restoring goes through the generic `:restore_version_api` / `:master_restore_version_api` actions
  rather than the `update` twins of the same name: `Ash.ActionInput.for_action/3` only accepts an
  action of type `:action`, and handed an update it raises rather than returning `{:error, _}`.

  See `MishkaBlog.BlogPost` for the table, filter and row-action definitions.
  """
  use MishkaCmsCore.ExtensionLiveView

  on_mount MishkaCmsCore.Accounts.AdminSite

  # Tells an agent receipt this page received the broadcast of the post it is about.
  on_mount MishkaCmsCore.Agent.UiObserver

  alias MishkaBlog.BlogPost
  alias MishkaBlogWeb.Live.Admin.Dashboard.{FormWindow, VersionsModal}
  alias MishkaCmsCore.Accounts.User
  alias MishkaCmsCoreWeb.Live.Admin.Windows
  alias MishkaCmsCoreWeb.Templates.CardChrome
  alias MishkaCmsCoreWeb.Templates.VersionHistory
  alias MishkaGervaz.Table.Web.UrlSync

  @form_modal "blog-post-form-modal"
  @versions_modal "post-versions-modal"
  @versions [
    resource: BlogPost,
    name: :title,
    modal: @versions_modal,
    not_found: gettext_noop("Post not found or access denied")
  ]

  @impl true
  def mount(_params, _session, socket) do
    socket = assign_new(socket, :current_user, fn -> nil end)

    new_socket =
      socket
      |> assign(:page_title, gettext("Blog Posts"))
      |> assign(:url_state, nil)
      |> assign(:linked_post, nil)
      |> VersionsModal.assign_defaults()
      |> FormWindow.attach()

    {:ok, new_socket}
  end

  @impl true
  def handle_params(params, uri, socket) do
    url_state = UrlSync.decode(params, uri, MishkaBlog.BlogPost)
    {:noreply, socket |> assign(:url_state, url_state) |> open_linked(params["post"])}
  end

  # A language chip opens that edition in the form the row's Edit action opens, so a post has one
  # edit path whichever language you reached it by.
  @impl true
  def handle_event("show_edition", %{"id" => post_id}, socket),
    do: {:noreply, open_form(socket, post_id)}

  def handle_event("close_versions", _params, socket) do
    {:noreply, VersionsModal.reset(socket)}
  end

  def handle_event("versions_prev_page", _params, socket) do
    {:noreply, VersionsModal.previous_page(socket, @versions)}
  end

  def handle_event("versions_next_page", _params, socket) do
    {:noreply, VersionsModal.next_page(socket, @versions)}
  end

  # Gervaz syncs a table's filters to the URL under its `url_sync` prefix, so the comments page can
  # be opened already filtered by handing it `comments_filter_post_id` — no extra state to pass and
  # the reader can clear it from the Post filter like any other.
  def handle_event("show_post_comments", %{"id" => post_id}, socket) when is_binary(post_id) do
    query = URI.encode_query(%{"comments_filter_post_id" => post_id})

    {:noreply, push_navigate(socket, to: path(socket, "/admin/dashboard/blog/comments?#{query}"))}
  end

  def handle_event("show_post_comments", _params, socket), do: {:noreply, socket}

  def handle_event("toggle_version_preview", %{"version-id" => version_id}, socket) do
    {:noreply, VersionsModal.toggle_preview(socket, version_id)}
  end

  def handle_event("restore_version", %{"version-id" => version_id}, socket) do
    {:noreply, VersionsModal.restore(socket, @versions, version_id)}
  end

  @impl true
  def handle_info({:form_saved, :create, _result}, socket) do
    {:noreply,
     socket
     |> Windows.close(@form_modal)
     |> put_flash(:success, gettext("Post created successfully"))}
  end

  def handle_info({:form_saved, :update, _result}, socket) do
    {:noreply,
     socket
     |> Windows.close(@form_modal)
     |> put_flash(:success, gettext("Post updated successfully"))}
  end

  def handle_info({:form_cancelled, _resource}, socket) do
    {:noreply, Windows.close(socket, @form_modal)}
  end

  def handle_info({:row_action, "show_versions", %{"id" => record_id}}, socket) do
    {:noreply, VersionsModal.show(socket, @versions, record_id)}
  end

  def handle_info({:put_flash, kind, message}, socket) do
    {:noreply, put_flash(socket, kind, message)}
  end

  def handle_info(
        %Phoenix.Socket.Broadcast{
          topic: "blog_post" <> _,
          payload: %Ash.Notifier.Notification{} = notification
        },
        socket
      ) do
    send_update(MishkaGervaz.Table.Web.Live,
      id: "posts-table",
      pubsub_notification: notification
    )

    {:noreply, socket}
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:load_versions, result, socket) do
    {:noreply, VersionsModal.loaded(socket, @versions, result)}
  end

  # The table then puts its own address in place of this one, and a patch clears the flash: what
  # was said about a post that is not there is said once more with it.
  defp open_linked(%{assigns: %{linked_post: before}} = socket, id)
       when is_binary(id) and before not in [id, {:missing, id}] do
    case connected?(socket) && read_post(socket.assigns.current_user, id) do
      false -> socket
      {:ok, %BlogPost{}} -> socket |> assign(:linked_post, id) |> open_form(id)
      _none -> socket |> assign(:linked_post, {:missing, id}) |> put_flash(:error, not_found())
    end
  end

  defp open_linked(%{assigns: %{linked_post: {:missing, _id}}} = socket, nil),
    do: socket |> assign(:linked_post, nil) |> put_flash(:error, not_found())

  defp open_linked(socket, _none), do: socket

  defp open_form(socket, post_id) do
    send_update(MishkaGervaz.Form.Web.Live,
      id: MishkaGervaz.Resource.Info.Form.component_id(BlogPost),
      record_id: post_id,
      reset: true
    )

    Windows.open(socket, @form_modal)
  end

  defp read_post(%User{site_id: nil} = user, id),
    do: Ash.get(BlogPost, id, action: :master_get, actor: user, not_found_error?: false)

  defp read_post(%User{site_id: site_id} = user, id),
    do: Ash.get(BlogPost, id, tenant: site_id, actor: user, not_found_error?: false)

  defp not_found, do: Gettext.gettext(MishkaCmsCore.Gettext, @versions[:not_found])
end
