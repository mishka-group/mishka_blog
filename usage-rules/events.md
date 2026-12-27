# Events

Every event a plugin can hear is named here, with its payload, in the commit that fires it. A plugin is a
`use MishkaInstaller.Event.Hook, event: "…"` module that its application supervises. `call/1` gets the payload, `call/2` the `meta` too.

## After a write

Told once the write is committed; what a plugin answers is not read. The payload is the record, the `meta` is
`%{actor: …, site_id: …, origin: …}`.

| Event | When |
|---|---|
| `blog:<resource>:after_<action>` | any create, update or destroy action of a resource, such as `blog:blog_post:after_publish` or `blog:comment:after_approve` |
| `blog:<resource>:after_save` | any create or update of a resource, whatever the action |

`<resource>` is `blog_post`, `blogger`, `blogger_follower`, `collection`, `comment`, `comment_vote`, `post_blogger`, `post_bookmark`,
`post_collection`, `post_rating`, `post_tag`, `tag`, `team`, `team_follower`, `team_member` or `team_permission`. A master's action has its
own name: `after_master_update`. `PostViewDaily` fires none.

## Before a write

The payload is the changeset, the `meta` as above. A plugin answers the changeset, changed or with an error, which refuses the write.
A plugin that raises refuses nothing, but for a publish: while a plugin of `blog:post:before_publish` cannot run, or when one
raises, the publish is refused.

| Event | Runs before |
|---|---|
| `blog:post:before_publish` | a post goes live, in every way it can: the Publish button, a master's, a save as published and its schedule, whose refused post is a draft again |
| `blog:blog_post:before_create` | a post is created, by a site's admin or by a master |
| `blog:comment:before_create_public` | a signed-in reader's comment is kept |

## Before a read

The payload is the `Ash.Query`, the `meta` is `%{actor: …, site_id: …}`. A plugin answers the query, narrowed or sorted. It runs on every
visit: keep it cheap.

| Event | The read |
|---|---|
| `blog:blog_post:query_published` | the published posts of a site |
| `blog:blogger:query_public_list`, `blog:blogger:query_public_by_slug` | the bloggers of a site, one of them |
| `blog:team:query_public_list`, `blog:team:query_public_by_slug` | the teams of a site, one of them |
| `blog:comment:query_public_list` | the comments a visitor reads |

## Of the blog itself

| Event | When | Payload |
|---|---|---|
| `blog:blog_post:render_content` | a post's body is drawn (`:rendered_content`) | `%{html: …}`; a plugin answers it with other HTML |
| `blog:post:can_publish` | a post is about to become published or scheduled by a person | `%{allowed?:, actor:, site_id:, blogger:, changeset:}`; a plugin changes `allowed?` |
| `blog:post:published` | a post became published, once its write is committed, by a person or by its schedule | `%{post:, site_id:, actor:}`, `actor` nil for the schedule |
| `blog:post:count_view` | a post is about to be counted as read | `%{count?:, site_id:, post_id:, user_agent:, current_user:}`; a plugin changes `count?` |
| `blog:post:viewed` | the views of the last minute were written | `%{views: [%{site_id:, post_id:, day:, views:, unique_readers:}]}` |
| `blog:dashboard:actions` | the blog dashboard draws its header | `%{actions: [], current_user:}`; a plugin adds its buttons (`MishkaBlog.Dashboard.Actions`) |
| `blog:analytics:panels` | the Analytics page lists its panels | the panels and who looks; a plugin adds one (`MishkaBlog.Dashboard.Analytics`) |
| `blog:analytics:panel` | one panel was read | `%{panel:, period:, current_user:, data:}`; a plugin changes `data` or fills its own panel |
| `blog:analytics:filters` | the Analytics page lists its filters | the filters and who looks; a plugin adds one |

The moduledoc of the module that fires each of them has a whole small plugin.

## Names that are no events

`MishkaBlog.Plugins.AgentActions` names each action an agent may call `blog:<resource>:<action>`, and two more places write such names
whole: `blog:blog_post:public_list`, `blog:blog_post:public_get`, `blog:collection:public_list`, `blog:collection:public_get`,
`blog:tag:public_list` and `blog:tag:public_get` are the reads the CMS hub may offer without a sign-in
(`MishkaBlog.Plugins.HubTools`), `blog:blog_post:publish` a write that keeps a receipt (`MishkaBlog.Plugins.AgentOperations`). No plugin hears them.
`blog:post:held_back` is the kind of the notification that says why a scheduled post is a draft again
(`MishkaBlog.Notifiers.PostHeldBack`).
