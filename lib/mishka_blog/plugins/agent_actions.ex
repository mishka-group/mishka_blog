# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Plugins.AgentActions do
  @moduledoc """
  Every Ash action of the blog an agent may call, on the core's `agent:actions` event
  (`MishkaCmsCore.Agent.Actions`). Each action of `MishkaBlog` is a plain map named
  `blog:<resource>:<action>`, paired with its `master_` twin, in the `content` group, with its own
  description as the summary. A reader of the event, such as the CMS hub, runs it as the person
  the agent acts for, so the resource's own policies decide what that person may do, as they do in
  the admin.

  The maps stand beside `MishkaBlog.Plugins.AgentOperations`, whose operations keep their names and
  their receipts, and `MishkaBlog.Plugins.HubTools`, the public reads a stranger may call.

  ## Left out, and why

    * The paper trail's `Version` resources of posts, categories, tags, bloggers and teams: a
      history row is written by the paper trail, never by a person, and is read through its
      record's `list_versions`, `get_with_versions` and `preview_version`.
    * The join rows (`PostBlogger`, `PostCollection`, `PostTag`, `TeamMember`, `TeamPermission`):
      written and removed through their parent's `assign_*`, `add_*` and `remove_*` actions, which
      check both records belong to the site.
    * `PostViewDaily`'s `record`, which `MishkaBlog.Views` writes from the page views it counted,
      and `purge_expired` and `destroy`, which the daily retention job runs. Its reads and the
      analytics numbers stay.
    * `BlogPost`'s `due_scheduled`: the publish job's read across every site. A person reads a
      site's scheduled posts with `scheduled`.
    * `BlogPost`'s and `Collection`'s `read_any`: every site's rows for loading relationships. A
      master reads them with `master_read`.
    * `Blogger`'s `comment_author`: the profile a comment's author relationship loads, kept to the
      comment's site by that relationship.
    * `CommentVote`'s `create_for_user`: a vote in another user's name, for seeds and tests. A vote
      is always the voter's own `create`.
    * The `restore_version_api` actions: the JSON:API form of `restore_version`, which agents run.
    * The default `destroy` of bookmarks, ratings and votes beside their `remove`, and of the
      followers beside their `unfollow`: the same delete under a second name.

  ## Rules

  What visitors see asks a person first, what they do not see yet runs alone.
  `MishkaBlog.AgentRules` hands the core what it can read of them: with a core that reads no `on:` yet, a
  rule that names what the record is asks for a draft too.

    * `:person` for every `permanent_destroy`: it takes a post, a category, a tag, a blogger, a team
      or a comment and its whole history out of the database, with no undo. An agent archives
      with `destroy` instead.
    * `:person` for a team's `assign_permissions`, `add_permission` and `remove_permission`: they
      change which permissions a team carries, and the CMS leaves permission changes to a person.
    * `:ask` for a post's `publish`, `unpublish` and `schedule`: each changes what readers see, now
      or at its time.
    * `:ask` for `destroy` of a post, a category, a tag, a blogger, a team and a comment: archiving
      takes it off the site's pages.
    * `:ask` for `unarchive` of a category, a tag, a blogger, a team and a comment: each is back on
      the site's pages at once. A post's `unarchive` makes it a draft, so it runs alone.
    * `:ask` for `restore_version` of a post, a category, a tag, a blogger and a team: it puts an
      older version's content back over the current one, and the panel confirms it too.
    * `:ask` for a comment's `approve`, `flag` and `mark_spam`: approving shows a comment to
      readers, and the other two take it off the page.
    * `:ask` for a `create` and an `update` that set `status` to what `publish` or `approve` would,
      the same change sent in one edit: a post to `published` or `scheduled`, a category and a team
      to `active`, a comment to `approved`, `flagged` or `spam`.
    * `:ask` for a change of a record visitors see now: the `update` of a published or scheduled post,
      of an active category or team and of an approved comment, a published or scheduled post's
      authors, categories and tags, an active category's posts, an active team's members, and an
      approved comment's `pin` and `unpin`. The same change of a draft runs alone, and so do the
      words of a comment that is flagged or spam.
    * `:ask` for the `update` of a tag and a blogger, a tag's posts and a blogger's teams: neither has
      a draft, so visitors see each change. A new one shows nowhere until a post carries it, so its
      `create` runs alone.

  ## Reads

  The generic actions that only read are declared `reads`, so a reader treats them as a read: a
  post's `feed`, the `preview_version` of a post, a blogger and a team (a category's and a tag's are
  read actions already), and the analytics numbers.

  `regenerate_share_card` of a post, a category, a tag, a blogger and a team draws the record's
  share card again in the background, as the Regenerate button of its Share image field does. It
  changes no row, so it runs alone.

  Everything else is a read or a change that can be undone, and runs alone.
  """

  use MishkaCmsCore.Agent.Actions,
    domains: [MishkaBlog],
    group: "content",
    skip: [
      {MishkaBlog.BlogPost.Version, :all, "written by the paper trail; read through the post"},
      {MishkaBlog.Collection.Version, :all,
       "written by the paper trail; read through the category"},
      {MishkaBlog.Tag.Version, :all, "written by the paper trail; read through the tag"},
      {MishkaBlog.Blogger.Version, :all, "written by the paper trail; read through the blogger"},
      {MishkaBlog.Team.Version, :all, "written by the paper trail; read through the team"},
      {MishkaBlog.PostBlogger, :all,
       "a join row, written through the post's assign_bloggers, add_blogger and remove_blogger"},
      {MishkaBlog.PostCollection, :all,
       "a join row, written through the post's and the category's assign, add and remove actions"},
      {MishkaBlog.PostTag, :all,
       "a join row, written through the post's and the tag's assign, add and remove actions"},
      {MishkaBlog.TeamMember, :all,
       "a join row, written through the team's and the blogger's assign, add and remove actions"},
      {MishkaBlog.TeamPermission, :all,
       "a join row, written through the team's assign, add and remove permission actions"},
      {MishkaBlog.PostViewDaily, [:record], "counted by the page view, not by a person"},
      {MishkaBlog.PostViewDaily, [:purge_expired, :destroy], "run by the daily retention job"},
      {MishkaBlog.BlogPost, [:due_scheduled],
       "the publish job's read across every site; a person reads scheduled"},
      {MishkaBlog.BlogPost, [:read_any],
       "every site's posts for loading relationships; a master reads master_read"},
      {MishkaBlog.Collection, [:read_any],
       "every site's categories for loading relationships; a master reads master_read"},
      {MishkaBlog.Blogger, [:comment_author],
       "loaded by a comment's author relationship, which keeps it to the comment's site"},
      {MishkaBlog.CommentVote, [:create_for_user],
       "a vote in another user's name, for seeds and tests; a vote is the voter's own create"},
      {MishkaBlog.BlogPost, [:restore_version_api], "the JSON:API form of restore_version"},
      {MishkaBlog.Collection, [:restore_version_api], "the JSON:API form of restore_version"},
      {MishkaBlog.Tag, [:restore_version_api], "the JSON:API form of restore_version"},
      {MishkaBlog.Blogger, [:restore_version_api], "the JSON:API form of restore_version"},
      {MishkaBlog.Team, [:restore_version_api], "the JSON:API form of restore_version"},
      {MishkaBlog.PostBookmark, [:destroy], "the same delete as remove"},
      {MishkaBlog.PostRating, [:destroy], "the same delete as remove"},
      {MishkaBlog.CommentVote, [:destroy], "the same delete as remove"},
      {MishkaBlog.BloggerFollower, [:destroy], "the same delete as unfollow"},
      {MishkaBlog.TeamFollower, [:destroy], "the same delete as unfollow"}
    ],
    reads: [
      {MishkaBlog.BlogPost, [:feed, :preview_version]},
      {MishkaBlog.Blogger, [:preview_version]},
      {MishkaBlog.Team, [:preview_version]},
      {MishkaBlog.PostViewDaily, [:analytics]}
    ],
    rules:
      MishkaBlog.AgentRules.readable([
        {MishkaBlog.BlogPost, :permanent_destroy, :person},
        {MishkaBlog.Collection, :permanent_destroy, :person},
        {MishkaBlog.Tag, :permanent_destroy, :person},
        {MishkaBlog.Blogger, :permanent_destroy, :person},
        {MishkaBlog.Team, :permanent_destroy, :person},
        {MishkaBlog.Comment, :permanent_destroy, :person},
        {MishkaBlog.Team, :assign_permissions, :person},
        {MishkaBlog.Team, :add_permission, :person},
        {MishkaBlog.Team, :remove_permission, :person},
        {MishkaBlog.BlogPost, :publish, :ask},
        {MishkaBlog.BlogPost, :unpublish, :ask},
        {MishkaBlog.BlogPost, :schedule, :ask},
        {MishkaBlog.BlogPost, :destroy, :ask},
        {MishkaBlog.Collection, :destroy, :ask},
        {MishkaBlog.Tag, :destroy, :ask},
        {MishkaBlog.Blogger, :destroy, :ask},
        {MishkaBlog.Team, :destroy, :ask},
        {MishkaBlog.Comment, :destroy, :ask},
        {MishkaBlog.BlogPost, :restore_version, :ask},
        {MishkaBlog.Collection, :restore_version, :ask},
        {MishkaBlog.Tag, :restore_version, :ask},
        {MishkaBlog.Blogger, :restore_version, :ask},
        {MishkaBlog.Team, :restore_version, :ask},
        {MishkaBlog.Comment, :approve, :ask},
        {MishkaBlog.Comment, :flag, :ask},
        {MishkaBlog.Comment, :mark_spam, :ask},
        {MishkaBlog.Collection, :unarchive, :ask},
        {MishkaBlog.Tag, :unarchive, :ask},
        {MishkaBlog.Blogger, :unarchive, :ask},
        {MishkaBlog.Team, :unarchive, :ask},
        {MishkaBlog.Comment, :unarchive, :ask},
        {MishkaBlog.BlogPost, :create, {:ask, when: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :update,
         {:ask,
          when: [status: ["published", "scheduled"]], on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :assign_bloggers, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :add_blogger, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :remove_blogger, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :assign_collections,
         {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :add_collection, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :remove_collection,
         {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :assign_tags, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :add_tag, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.BlogPost, :remove_tag, {:ask, on: [status: ["published", "scheduled"]]}},
        {MishkaBlog.Collection, :create, {:ask, when: [status: ["active"]]}},
        {MishkaBlog.Collection, :update,
         {:ask, when: [status: ["active"]], on: [status: ["active"]]}},
        {MishkaBlog.Collection, :assign_posts, {:ask, on: [status: ["active"]]}},
        {MishkaBlog.Collection, :add_post, {:ask, on: [status: ["active"]]}},
        {MishkaBlog.Collection, :remove_post, {:ask, on: [status: ["active"]]}},
        {MishkaBlog.Tag, :update, :ask},
        {MishkaBlog.Tag, :assign_posts, :ask},
        {MishkaBlog.Tag, :add_post, :ask},
        {MishkaBlog.Tag, :remove_post, :ask},
        {MishkaBlog.Blogger, :update, :ask},
        {MishkaBlog.Blogger, :assign_teams, :ask},
        {MishkaBlog.Blogger, :add_team, :ask},
        {MishkaBlog.Blogger, :remove_team, :ask},
        {MishkaBlog.Team, :create, {:ask, when: [status: ["active"]]}},
        {MishkaBlog.Team, :update, {:ask, when: [status: ["active"]], on: [status: ["active"]]}},
        {MishkaBlog.Team, :assign_members, {:ask, on: [status: ["active"]]}},
        {MishkaBlog.Team, :add_member, {:ask, on: [status: ["active"]]}},
        {MishkaBlog.Team, :remove_member, {:ask, on: [status: ["active"]]}},
        {MishkaBlog.Comment, :create, {:ask, when: [status: ["approved", "flagged", "spam"]]}},
        {MishkaBlog.Comment, :update,
         {:ask, when: [status: ["approved", "flagged", "spam"]], on: [status: ["approved"]]}},
        {MishkaBlog.Comment, :pin, {:ask, on: [status: ["approved"]]}},
        {MishkaBlog.Comment, :unpin, {:ask, on: [status: ["approved"]]}}
      ])
end
