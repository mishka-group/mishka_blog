# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.CommentThreadTest do
  @moduledoc """
  A comment's parent is a comment of the same post, whichever action writes it and whoever calls it,
  and never a reply below the comment; a comment with replies stays on its post. A row that already
  had a parent of another post can still be edited.
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaBlog.Comment
  alias MishkaBlog.Resources.Helpers.CommentThread

  @other_post "Parent comment must belong to the same post."
  @below "A comment cannot answer one of the replies below it."
  @stays "This comment has replies, so it stays on its post."

  setup do
    site = create_site!()
    post = create_blog_post!(site_id: site.id)
    other_post = create_blog_post!(site_id: site.id)

    {:ok,
     site: site,
     post: post,
     other_post: other_post,
     comment: create_comment!(post_id: post.id),
     on_other_post: create_comment!(post_id: other_post.id)}
  end

  defp create(:create_public, params, site),
    do: write(:create_public, params, tenant: site.id, actor: create_user!(site_id: site.id))

  defp create(:create, params, site) do
    write(:create, Map.merge(params, %{status: :approved, guest_name: "Ada"}),
      tenant: site.id,
      authorize?: false
    )
  end

  defp create(:master_create, params, site) do
    write(:master_create, Map.merge(params, %{status: :approved, site_id: site.id}),
      authorize?: false
    )
  end

  defp write(action, params, opts) do
    Comment
    |> Ash.Changeset.for_create(action, Map.put(params, :content, "A reply"), opts)
    |> Ash.create()
  end

  defp save(comment, :update, params) do
    comment
    |> Ash.Changeset.for_update(:update, params, tenant: comment.site_id, authorize?: false)
    |> Ash.update()
  end

  defp save(comment, :master_update, params) do
    comment
    |> Ash.Changeset.for_update(:master_update, params, authorize?: false)
    |> Ash.update()
  end

  defp reply!(comment),
    do: create_comment!(post_id: comment.post_id, parent_comment_id: comment.id)

  defp archive!(comment),
    do: Ash.destroy!(comment, action: :destroy, tenant: comment.site_id, authorize?: false)

  defp refusals({:error, %Ash.Error.Invalid{errors: errors}}),
    do: Enum.map(errors, &{Map.get(&1, :field), Map.get(&1, :message)})

  for action <- [:create_public, :create, :master_create] do
    test "#{action} takes a parent of the same post and refuses one of another", ctx do
      assert {:ok, reply} =
               create(
                 unquote(action),
                 %{post_id: ctx.post.id, parent_comment_id: ctx.comment.id},
                 ctx.site
               )

      assert reply.parent_comment_id == ctx.comment.id

      assert refusals(
               create(
                 unquote(action),
                 %{post_id: ctx.post.id, parent_comment_id: ctx.on_other_post.id},
                 ctx.site
               )
             ) == [parent_comment_id: @other_post]
    end

    test "#{action} refuses a parent of another site as one that is not there", ctx do
      foreign = create_comment!()

      for parent_id <- [foreign.id, Ash.UUID.generate()] do
        refused =
          refusals(
            create(
              unquote(action),
              %{post_id: ctx.post.id, parent_comment_id: parent_id},
              ctx.site
            )
          )

        assert refused != []
        assert Enum.all?(refused, &match?({:parent_comment_id, _message}, &1))
        refute {:parent_comment_id, @other_post} in refused
      end
    end
  end

  for action <- [:update, :master_update] do
    test "#{action} refuses a parent of another post", ctx do
      assert refusals(
               save(ctx.comment, unquote(action), %{parent_comment_id: ctx.on_other_post.id})
             ) == [parent_comment_id: @other_post]
    end

    test "#{action} refuses a reply below the comment, at any depth, an archived one between",
         ctx do
      reply = reply!(ctx.comment)
      deeper = reply!(reply)

      for parent <- [reply, deeper] do
        assert refusals(save(ctx.comment, unquote(action), %{parent_comment_id: parent.id})) ==
                 [parent_comment_id: @below]
      end

      archive!(reply)

      assert refusals(save(ctx.comment, unquote(action), %{parent_comment_id: deeper.id})) ==
               [parent_comment_id: @below]

      assert {:ok, moved} =
               save(deeper, unquote(action), %{parent_comment_id: ctx.comment.id})

      assert moved.parent_comment_id == ctx.comment.id
    end

    test "#{action} still saves the text of a comment whose stored parent is of another post",
         ctx do
      misplaced =
        Ash.Seed.seed!(Comment, %{
          site_id: ctx.site.id,
          post_id: ctx.post.id,
          parent_comment_id: ctx.on_other_post.id,
          status: :approved,
          content: "Before"
        })

      assert {:ok, %{content: "After"}} = save(misplaced, unquote(action), %{content: "After"})

      assert {:ok, %{parent_comment_id: nil}} =
               save(misplaced, unquote(action), %{parent_comment_id: nil})
    end
  end

  test "a comment moves to another post only without a parent and without replies", ctx do
    reply = reply!(ctx.comment)
    to_other_post = %{post_id: ctx.other_post.id}

    assert refusals(save(ctx.comment, :update, to_other_post)) == [post_id: @stays]

    assert refusals(save(reply, :update, to_other_post)) == [parent_comment_id: @other_post]

    assert {:ok, moved} = save(reply, :update, Map.put(to_other_post, :parent_comment_id, nil))
    assert moved.post_id == ctx.other_post.id
  end

  test "a branch is the comment and what is below it, and ends when stored rows answer each other",
       ctx do
    first = reply!(ctx.comment)
    second = reply!(first)
    _beside = create_comment!(post_id: ctx.post.id)

    assert Enum.sort(CommentThread.branch(ctx.comment)) ==
             Enum.sort([ctx.comment.id, first.id, second.id])

    circle = Ash.UUID.generate()

    other =
      Ash.Seed.seed!(Comment, %{
        site_id: ctx.site.id,
        post_id: ctx.post.id,
        status: :approved,
        content: "One"
      })

    Ash.Seed.seed!(Comment, %{
      id: circle,
      site_id: ctx.site.id,
      post_id: ctx.post.id,
      parent_comment_id: other.id,
      status: :approved,
      content: "Two"
    })

    MishkaBlog.Repo.query!(
      "UPDATE mishka_blog_comments SET parent_comment_id = $1 WHERE id = $2",
      [Ecto.UUID.dump!(circle), Ecto.UUID.dump!(other.id)]
    )

    assert Enum.sort(CommentThread.branch(other)) == Enum.sort([other.id, circle])
  end

  test "the rule asks one read of a new reply and none of a comment with no parent", ctx do
    threads = fn params ->
      queries_while(fn -> {:ok, _comment} = create(:create_public, params, ctx.site) end)
      |> Enum.count(&(&1 =~ "mishka_blog_comments" and &1 =~ "!=" and &1 =~ "\"post_id\""))
    end

    assert threads.(%{post_id: ctx.post.id}) == 0
    assert threads.(%{post_id: ctx.post.id, parent_comment_id: ctx.comment.id}) == 1
  end
end
