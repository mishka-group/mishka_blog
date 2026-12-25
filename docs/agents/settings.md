# Settings: where a value lives, and a form two people have open

Read this before you add a switch, a number or a secret a site may change. The shape is the one of mishka_commerce
(`mishka_commerce/lib/mishka_commerce/settings.ex` and `store/`).

The blog's settings, their types and defaults: `usage-rules/settings.md`. They stand on the CMS's Settings page, tab Blog, and four plugins
define them on `settings:register`: `plugins/blog_settings.ex` (feeds and views), `plugins/post_address.ex` (where a post is read; saving it moves
the page), `notifiers/notify_settings.ex` (who is told of a new post) and `dashboard/widget_settings.ex` (each person's own cards). Who may write
one is the core's rule for the Settings page.

## Where a value lives

| It is | It lives in |
|---|---|
| a fact of the site that other rows or reads need | a column of one profile row a site |
| a switch or a number | a setting: defined on the event `settings:register` |
| a plugin's switch or its settings | a setting named after the plugin, through the one module that switches plugins |
| what only one plugin reads | the guarded_struct the plugin names, filled in on the plugin's page |
| a list a person keeps (a saved view, a set of rows) | a resource |

## A switch or a number

```elixir
defmodule MishkaBlog.Plugins.OpenSetting do
  @moduledoc "The settings of Mishka Blog."

  use MishkaInstaller.Event.Hook, event: "settings:register", initial: %{priority: 60}
  use Gettext, backend: MishkaCmsCore.Gettext

  @impl true
  def call(%{definitions: definitions} = data) do
    open =
      MishkaCmsCore.Settings.define("blog.open", :boolean,
        default: false,
        scope: :site,
        group: gettext_noop("Mishka Blog"),
        permission: ["admin:dashboard:blog:settings"]
      )

    {:reply, %{data | definitions: definitions ++ [open]}}
  end
end
```

- The key begins with the area, `blog.`, and another package's with its own name after that. Its type and its options are those
  of `MishkaCmsCore.Settings.define/3`; an `:integer` takes `min:`, `max:` and `unit:`. Its label is `gettext_noop/1`.
- It is read from a cache, with no query, and written through one function that checks the person's permission and the limits, and
  writes a line of what changed.

## What must stay true

- **A form two people may have open** holds the version it was opened with, and a save over a newer one is refused with what the
  other person changed (`form_templates/meanwhile.ex` of mishka_commerce).
- **A secret** is named by its struct, sealed as it is written and never sent back to a browser: the box says that one is kept.
  A page with such a form is `use Phoenix.LiveView, log: false`. Mishka Blog keeps no secret; mishka_commerce shows how one is sealed
  (`mishka_commerce/lib/mishka_commerce/extend/`).
- **What stops a site's work asks first and tells after**, and drops what the sidebar kept
  ([extension-wiring.md](extension-wiring.md), rule 6).
- **A setting that is a list** tells in the history what was added and what was taken off, and every logged action has a
  sentence a person reads; a test fails on one without.

## Traps

- A setting saved in an async test is not in the cache after: the cache reads the row back in a process of its own. A test fills
  the cache alone, or is `async: false` and clears the setting in `on_exit`: the sandbox does not roll the memory back.
- What a setting is, is known to the whole node: a test that defines one puts the old list back.
- `guarded_struct`'s `builder` makes atoms of the keys of a map field: a map whose keys are data is a `dynamic_field`.
- A tile worked out in a template from rows goes stale: give it an assign that changes.
