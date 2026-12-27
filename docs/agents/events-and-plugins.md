# Events and plugins: for an agent who fires one

How Mishka Blog asks and tells plugins, and how a new event is added. Every extension point is a
`mishka_installer` event. What a plugin's author reads is `usage-rules.md`: the payload of every event is in
`usage-rules/events.md` and nowhere else. How a plugin itself is written: [writing-a-plugin.md](writing-a-plugin.md).

| Part | Where |
|---|---|
| after a write, `blog:<resource>:after_<action>` and `after_save` | the core's notifier `PluginHook`, listed by every resource but `PostViewDaily` |
| before a write | the core's change `PluginBeforeHook`, on `:create` and `:master_create` of a post, under one name, and `:create_public` of a comment |
| before a read | the core's preparation `PluginQueryHook`, on six public reads |
| a post's HTML | the core's calculation `RenderContent` (`:rendered_content` of a post) |
| a publish | `resources/__validations/publish_directly.ex` asks who may, `resources/__changes/publish_lifecycle.ex` asks whether this post may and tells |
| a view | `MishkaBlog.Views` asks and tells |
| the dashboard and Analytics | `dashboard/actions.ex`, `dashboard/analytics.ex` |

There is no module that holds every name and no runner here: an event of a resource gets its name from the core's change, and any
other one is `event/0` of the module that fires it. `MishkaCommerce.Events` and `MishkaCommerce.PluginRun` are the shape to copy the day
there are many.

## What is a plugin, and how an event is named

Hard rules 5 and 26 in full.

- **Plugin-based everywhere**: every place another package may want to extend fires an event. Here: the
  queries of the public lists, a post's HTML, the right to publish, the header of the dashboard, the panels and filters of Analytics.
- **Event names follow one rule** and are written once: `blog:<page>:<place>` is a place on a page a plugin
  fills, `blog:<record>:before_<verb>` runs before Mishka Blog does something and its answer is read, and a
  past tense (`blog:post:published`) tells what happened, nothing is read back. A `before_` point that
  cannot run, raises or runs out of time refuses the action: a failing plugin is never the same as no plugin. A plugin
  that is off leaves no part on any page. Every event a plugin can hear is named in `usage-rules/events.md` in the
  commit that fires it.

**Where the code is behind that rule**: the core's `PluginBeforeHook` refuses when its plugins cannot run, or when one raises, only
with `event: :save`. Under the name of an action, as here, the write goes on as if no plugin had been asked. `TODO.md` has the line.

## Ask and tell

- **Ask before the write**, and tell after commit. `PluginBeforeHook` asks in a `before_action`, inside the transaction, so a slow plugin
  holds it: keep it for creates.
- **Tell after commit**: `PluginHook` is a notifier, and `PublishLifecycle` tells once its write is committed.
- Give the payload the record and never a secret, a visitor's text or an address of a person where an id is enough. It carries the
  site: as `site_id` in the payload or in the `meta`.
- What comes back is another package's input: check it as you check a form's, and leave out what has another shape
  (`MishkaBlog.Dashboard.Actions`).
- **An event that nobody answers changes nothing**: the default is what the code would do with no plugin.
- **A notice may be lost** when the server stops. What somebody waits for is a row first, handed on by a job
  ([jobs-that-run-twice.md](jobs-that-run-twice.md)).

## A new event is done when

1. its name is written once, as `event/0` of the module that fires it, whose moduledoc has the payload and a small plugin;
2. a test asserts it with a plugin that hears it, changes it or refuses it (`test/support/plugins/`);
3. its row in `usage-rules/events.md` has its payload; `agent_files_test.exs` fails until it is there.

A name that nothing fires yet says "not yet" in that table, so nobody builds on it.

## Traps already met

- `Hook.call/3` of the installer answers the input unchanged when a plugin raises. A question whose "no" matters gives it what to
  answer then: `cannot_run:` and `raised:`, as the core's `PluginBeforeHook` does for a save.
- A plugin's exception holds its payload. Log what kind of failure and where, never its text.
- A plugin registers from its own process, and one left in Mnesia by a killed run is swept at boot by `test/test_helper.exs`.
- The events of one record come with `master_` twins: a master's `:master_update` fires `after_master_update`, not `after_update`.
  Who must hear every save listens on `after_save`.
