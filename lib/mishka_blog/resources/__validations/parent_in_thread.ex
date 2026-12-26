# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Validations.ParentInThread do
  @moduledoc """
  Keeps a comment and its parent in one thread, whoever writes: the parent is a comment of the same
  post and not a reply below the comment, and a comment with replies stays on its post.

      validate MishkaBlog.Resources.Validations.ParentInThread,
        where: [changing(:parent_comment_id)]

  The thread is drawn from the top down on the page of one post, so a reply whose parent is elsewhere
  is missing under its own post and shown under the other, and comments that answer each other are
  shown nowhere.

  A parent that is not there, is archived or is of another site is left to
  `MishkaCmsCore.Runtime.Resources.Validations.SameSiteReference`, and the comment itself as its
  parent to `MishkaBlog.Resources.Validations.NotItsOwnParent`.
  """
  use Ash.Resource.Validation
  use Gettext, backend: MishkaCmsCore.Gettext

  require Ash.Query

  alias MishkaBlog.Comment
  alias MishkaBlog.Resources.Helpers.CommentThread

  @impl true
  def validate(%{data: comment, action_type: type} = changeset, _opts, _context) do
    site_id = Ash.Changeset.get_attribute(changeset, :site_id)
    post_id = Ash.Changeset.get_attribute(changeset, :post_id)
    parent_id = Ash.Changeset.get_attribute(changeset, :parent_comment_id)

    cond do
      elsewhere?(parent_id, post_id, site_id) ->
        {:error,
         field: :parent_comment_id,
         message: dgettext_noop("errors", "Parent comment must belong to the same post.")}

      type == :update and below?(changeset, comment, parent_id) ->
        {:error,
         field: :parent_comment_id,
         message: dgettext_noop("errors", "A comment cannot answer one of the replies below it.")}

      type == :update and leaves_replies?(changeset, comment) ->
        {:error,
         field: :post_id,
         message: dgettext_noop("errors", "This comment has replies, so it stays on its post.")}

      true ->
        :ok
    end
  end

  defp elsewhere?(parent_id, post_id, site_id)
       when is_nil(parent_id) or is_nil(post_id) or is_nil(site_id),
       do: false

  defp elsewhere?(parent_id, post_id, site_id) do
    Comment
    |> Ash.Query.for_read(:any_state, %{}, tenant: site_id, authorize?: false)
    |> Ash.Query.filter(id == ^parent_id and post_id != ^post_id)
    |> Ash.exists?()
  end

  defp below?(_changeset, _comment, nil), do: false
  defp below?(_changeset, %{id: id}, id), do: false

  defp below?(changeset, comment, parent_id),
    do:
      Ash.Changeset.changing_attribute?(changeset, :parent_comment_id) and
        parent_id in CommentThread.branch(comment)

  defp leaves_replies?(changeset, %{id: id, site_id: site_id}) do
    Ash.Changeset.changing_attribute?(changeset, :post_id) and
      Comment
      |> Ash.Query.for_read(:any_state, %{}, tenant: site_id, authorize?: false)
      |> Ash.Query.filter(parent_comment_id == ^id)
      |> Ash.exists?()
  end
end
