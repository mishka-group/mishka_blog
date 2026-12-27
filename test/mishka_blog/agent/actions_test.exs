# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Agent.ActionsTest do
  @moduledoc """
  The contract of `MishkaBlog.Plugins.AgentActions`: every action of `MishkaBlog` is declared or
  skipped with a reason, each declared map names real actions, no name is served twice, and every
  declared action carries a description of its own. Then the rules it gives the actions that
  readers notice or that cannot be undone.
  """
  use MishkaCmsCore.Test.AgentActionsCase,
    plugin: MishkaBlog.Plugins.AgentActions,
    summaries: :required

  alias MishkaBlog.AgentRules
  alias MishkaBlog.Plugins.AgentActions
  alias MishkaCmsCore.Agent.Actions

  defp declared, do: Map.new(Actions.actions(AgentActions), &{&1.name, &1})

  # What a rule says of the record. A core that reads no `on:` yet serves none.
  defp on(action), do: Map.get(action, :rule_on)

  test "a permanent delete and a team's permissions are left to a person" do
    declared = declared()

    for resource <- ~w(blog_post collection tag blogger team comment),
        do: assert(declared["blog:#{resource}:permanent_destroy"].rule == :person)

    for action <- ~w(assign_permissions add_permission remove_permission),
        do: assert(declared["blog:team:#{action}"].rule == :person)
  end

  test "what changes the pages readers see asks first, and its undo runs alone" do
    declared = declared()

    for name <- ~w(blog_post:publish blog_post:unpublish blog_post:schedule blog_post:destroy
                   collection:destroy tag:destroy blogger:destroy team:destroy comment:destroy
                   comment:approve comment:flag comment:mark_spam),
        do: assert(declared["blog:#{name}"].rule == :ask)

    for resource <- ~w(blog_post collection tag blogger team),
        do: assert(declared["blog:#{resource}:restore_version"].rule == :ask)

    for resource <- ~w(collection tag blogger team comment),
        do:
          assert(
            {declared["blog:#{resource}:unarchive"].rule,
             on(declared["blog:#{resource}:unarchive"])} == {:ask, nil}
          )

    # It is back as a draft.
    for name <- ~w(blog_post:unarchive blog_post:read tag:create blogger:create),
        do: assert(declared["blog:#{name}"].rule == nil)
  end

  test "a change of what visitors see asks first, the same change of a draft runs alone" do
    declared = declared()
    shown = %{status: ["published", "scheduled"]}

    for {resource, actions, on} <- [
          {"blog_post",
           ~w(update assign_bloggers add_blogger remove_blogger assign_collections add_collection
              remove_collection assign_tags add_tag remove_tag), shown},
          {"collection", ~w(update assign_posts add_post remove_post), %{status: ["active"]}},
          {"team", ~w(update assign_members add_member remove_member), %{status: ["active"]}},
          {"comment", ~w(update pin unpin), %{status: ["approved"]}}
        ],
        action <- actions do
      declared = declared["blog:#{resource}:#{action}"]

      assert declared.rule == :ask
      assert on(declared) == if(AgentRules.on_the_record?(), do: on)
    end

    # Neither has a draft.
    for name <- ~w(tag:update tag:assign_posts tag:add_post tag:remove_post
                   blogger:update blogger:assign_teams blogger:add_team blogger:remove_team) do
      assert %{rule: :ask, rule_when: nil} = declared["blog:#{name}"]
      assert on(declared["blog:#{name}"]) == nil
    end
  end

  test "a core that reads no `on:` yet is asked at least as often" do
    rules = [
      {MishkaBlog.Comment, :pin, {:ask, on: [status: ["approved"]]}},
      {MishkaBlog.Comment, :update, {:ask, when: [status: ["spam"]], on: [status: ["approved"]]}},
      {MishkaBlog.Comment, :create, {:ask, when: [status: ["spam"]]}},
      {MishkaBlog.Comment, :destroy, :ask}
    ]

    assert AgentRules.readable(rules, true) == rules

    assert AgentRules.readable(rules, false) == [
             {MishkaBlog.Comment, :pin, :ask},
             {MishkaBlog.Comment, :update, {:ask, when: [status: ["spam"]]}},
             {MishkaBlog.Comment, :create, {:ask, when: [status: ["spam"]]}},
             {MishkaBlog.Comment, :destroy, :ask}
           ]
  end

  test "an edit that publishes or moderates in one call asks first, a plain edit runs alone" do
    declared = declared()

    for name <- ~w(blog_post:create blog_post:update),
        do:
          assert(
            %{rule: :ask, rule_when: %{status: ["published", "scheduled"]}} =
              declared["blog:#{name}"]
          )

    for name <- ~w(comment:create comment:update),
        do:
          assert(
            %{rule: :ask, rule_when: %{status: ["approved", "flagged", "spam"]}} =
              declared["blog:#{name}"]
          )

    for name <- ~w(collection:create collection:update team:create team:update),
        do: assert(%{rule: :ask, rule_when: %{status: ["active"]}} = declared["blog:#{name}"])

    assert %{rule: nil, rule_when: nil} = declared["blog:blog_post:unarchive"]
  end

  test "a tenant action is paired with its master twin, and the analytics numbers are declared" do
    declared = declared()

    assert %{action: :publish, master_action: :master_publish, open_to: :staff} =
             declared["blog:blog_post:publish"]

    assert %{action: :analytics, master_action: :master_analytics, group: "content"} =
             declared["blog:post_view_daily:analytics"]
  end

  test "the generic actions that only read are declared reads, and run alone" do
    declared = declared()

    for name <- ~w(blog_post:feed blog_post:preview_version blogger:preview_version
                   team:preview_version collection:preview_version tag:preview_version
                   post_view_daily:analytics),
        do: assert(%{type: :read, rule: nil} = declared["blog:#{name}"])

    assert %{type: :update} = declared["blog:blog_post:restore_version"]
  end

  test "a record's version reads tell an agent they leave archived records out" do
    declared = declared()

    for resource <- ~w(blog_post collection tag blogger team),
        action <- ~w(get_with_versions list_versions),
        do: assert(declared["blog:#{resource}:#{action}"].summary =~ "not archived")
  end

  test "what a job, the paper trail or a parent writes is no tool" do
    declared = declared()

    refute Map.has_key?(declared, "blog:post_view_daily:record")
    refute Map.has_key?(declared, "blog:post_view_daily:purge_expired")
    refute Map.has_key?(declared, "blog:blog_post:due_scheduled")
    refute Map.has_key?(declared, "blog:post_tag:assign")
    refute Map.has_key?(declared, "blog:blog_post_version:read")
    refute Map.has_key?(declared, "blog:comment_vote:create_for_user")
  end
end
