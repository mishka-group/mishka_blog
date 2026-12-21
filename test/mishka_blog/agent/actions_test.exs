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

  alias MishkaBlog.Plugins.AgentActions
  alias MishkaCmsCore.Agent.Actions

  defp declared, do: Map.new(Actions.actions(AgentActions), &{&1.name, &1})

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

    for name <- ~w(blog_post:unarchive comment:pin blog_post:read),
        do: assert(declared["blog:#{name}"].rule == nil)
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
