# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Helpers.CommentThread do
  @moduledoc """
  Which comments a comment may answer: one of the same post, never itself and never a reply below it.
  `MishkaBlog.Resources.Validations.ParentInThread` refuses any other parent, and the comment form's
  Parent Comment offers none.
  """

  require Ash.Query

  alias MishkaBlog.Comment

  @doc """
  Narrows `query` to the comments the comment in the form `state` may answer: those of the form's
  post, and on an edit without the comment itself and the replies below it.
  """
  @spec parents(Ash.Query.t(), map()) :: Ash.Query.t()
  def parents(query, %{field_values: values} = state) do
    query
    |> Ash.Query.filter_input(%{post_id: Map.get(values, :post_id)})
    |> without(edited(state))
  end

  @doc """
  The ids of `comment` and of every reply below it, archived ones too. One read for each level of
  replies, and one for the level that holds none.
  """
  @spec branch(%{:id => String.t(), :site_id => String.t(), optional(atom()) => term()}) ::
          [String.t()]
  def branch(%{id: id, site_id: site_id}), do: branch([id], [id], site_id)

  defp branch([], found, _site_id), do: found

  defp branch(level, found, site_id) do
    below =
      Comment
      |> Ash.Query.for_read(:any_state, %{}, tenant: site_id, authorize?: false)
      |> Ash.Query.filter(parent_comment_id in ^level and id not in ^found)
      |> Ash.Query.select([:id])
      |> Ash.read!()
      |> Enum.map(& &1.id)

    branch(below, found ++ below, site_id)
  end

  defp without(query, nil), do: query
  defp without(query, comment), do: Ash.Query.filter(query, id not in ^branch(comment))

  defp edited(%{mode: :update, form: %{source: %{data: %{id: id} = comment}}})
       when is_binary(id),
       do: comment

  defp edited(_adding), do: nil
end
