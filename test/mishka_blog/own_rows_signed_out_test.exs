# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.OwnRowsSignedOutTest do
  @moduledoc """
  A removal of many rows by a caller who is not signed in is refused, not answered as done on no
  row: a reader's own bookmarks, votes, ratings and follows.
  """
  use MishkaBlog.DataCase, async: false

  require Ash.Query

  @cases [
    {:create_post_bookmark!, :remove},
    {:create_comment_vote!, :remove},
    {:create_post_rating!, :remove},
    {:create_blogger_follower!, :unfollow},
    {:create_team_follower!, :unfollow}
  ]

  for {factory, removal} <- @cases do
    test "#{factory} the row of a reader stays when nobody signed in removes it with others" do
      row = apply(MishkaBlog.Test.Factory, unquote(factory), [])

      assert %{status: :error, errors: [%Ash.Error.Forbidden{} | _]} =
               row.__struct__
               |> Ash.Query.filter(id == ^row.id)
               |> Ash.bulk_destroy(unquote(removal), %{}, actor: nil, return_errors?: true)

      assert {:ok, _row} = Ash.get(row.__struct__, row.id, authorize?: false)
    end
  end
end
