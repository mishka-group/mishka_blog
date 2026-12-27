# Extension wiring: how Mishka Blog joins Mishka CMS

Mishka Blog is one of the two reference extensions of Mishka CMS, with `mishka_document`. It has:

- a `_web` side with its own routes;
- admin pages under `/admin/dashboard/blog`;
- an entry in the admin sidebar;
- an install button for each site.

All of these are mishka_installer plugins or core behaviours. The core never names this
extension, and the host only in its config, so removing the package removes everything it added. Read this page before adding a
page, a route, a menu entry or a plugin. Paths are in the `__extensions/` folder of the CMS checkout.

**What it gives**

| Part | What |
|---|---|
| Domain | `MishkaBlog`, in `lib/mishka_blog/mishka_blog.ex` |
| Routes | eight admin pages under `/blog`, the feeds under `:api`, no `:public` page |
| Kit and pages | `priv/cms_ui_kits/mishka_blog.json`, and nine sample pages and a snippet from `MishkaBlog.Provision` |
| Plugins it runs | the list `MishkaBlog.Application.plugins/0`, in groups with a comment each |

**The events it listens on**: `dashboard:widgets`, `settings:register`, `sidebar:menus`, `installer:extension:install`, `installer:seed`,
`seo:sitemap:urls`, `runtime:page:records`, `runtime:page:seo`, `runtime:page:moved`, `runtime:page:source`, `runtime:page:frame`,
`runtime:translations:used_keys`, `runtime:compile:content_components`, `runtime:share_card:targets`, `agent:operations`, `agent:actions`,
`hub:tools`, `knowledge:sources`, and its own `after_save` and `blog:post:published`.

## Files to copy from

| Part | Copy from |
|---|---|
| Application and the `plugins/0` list | `mishka_document/lib/mishka_document/application.ex` and `mishka_blog/lib/mishka_blog/application.ex` (many events, grouped and commented) |
| Routes | `mishka_document/lib/mishka_document_web/routes.ex`; core's `MishkaCmsCore.ExtensionRouter` moduledoc |
| Sidebar and page permissions | `mishka_document/lib/mishka_document_web/sidebar_menu.ex`; `MishkaCmsCore.Sidebar`, `MishkaCmsCore.Sidebar.Item` |
| Install on a site | `mishka_document/lib/mishka_document/plugins/installer.ex` and `provision.ex`; `MishkaCmsCore.Runtime.ExtensionProvision`, `MishkaCmsCore.Install.Extensions` |
| An admin page | `mishka_document/lib/mishka_document_web/live/admin/dashboard/tag/` (`index.ex` + `index.html.heex`); `MishkaCmsCore.ExtensionLiveView` |
| A custom gervaz list | `mishka_blog/lib/mishka_blog_web/templates/post_card.ex`; `MishkaCmsCoreWeb.Templates.CardChrome` |
| Domain and repo | `mishka_document/lib/mishka_document.ex`, `repo.ex` |
| Dashboard cards | `mishka_blog/lib/mishka_blog/dashboard/widgets/`; `MishkaCmsCore.Dashboard.Widget` |
| The test host | `mishka_document/test/support/` (`router.ex`, `endpoint.ex`, `conn_case.ex`, `data_case.ex`, `factory.ex`) |
| A settings tab and a seed | `mishka_blog/lib/mishka_blog/plugins/blog_settings.ex`, `plugins/seed.ex` |
| Top bar, status, checks, activity | the core's moduledocs, each with an example: `MishkaCmsCore.Layouts.TopbarNeeds`, `Layouts.TopbarSearch`, `Layouts.SidebarStatus`, `Install.DoctorChecks`, `Activity.Behaviours.UnionSource` |

## The modules

The tree, with what each file is for: [../STRUCTURE.md](../STRUCTURE.md), "This project".

A **plugin** here is a `use MishkaInstaller.Event.Hook` module, in the folder `plugins/`; other extensions call the same thing a hook.
Every one is listed in `Application.plugins/0`.

**An extension with many areas** gives each area one module that answers its hooks, routes, menu entries and settings, and one
Spark fragment of the domain with its resources; `Application`, `Routes` and `SidebarMenu` fold those answers together. To add
something, write it in the area's own file, and no shared file changes. The shape to copy is
`mishka_commerce/lib/mishka_commerce/area.ex` with `areas.ex`.

## The application: every plugin in one list

```elixir
defmodule MishkaBlog.Application do
  use Application

  # Sets Mishka Blog up on a site when an admin asks for it (`installer:extension:install`).
  @provision [MishkaBlog.Plugins.Installer]
  # The entry in the admin sidebar (`sidebar:menus`).
  @sidebar_menus [MishkaBlogWeb.SidebarMenu]
  # One group per event, each with a comment naming it.

  @doc "Every mishka_installer plugin this extension ships; one left out never registers."
  @spec plugins() :: [module()]
  def plugins, do: @provision ++ @sidebar_menus

  @impl true
  def start(_type, _args) do
    Supervisor.start_link(plugins(), strategy: :one_for_one, name: MishkaBlog.Supervisor)
  end
end
```

- A plugin works only once it is in `plugins/0`.
- Group the plugins by the event they listen on, with one comment per group.
- Oban and its queues belong to the host (`AshOban.config/2` over the host's `:ash_domains`). The
  extension never starts Oban.

## Routes: `MishkaBlogWeb.Routes`

```elixir
defmodule MishkaBlogWeb.Routes do
  @behaviour MishkaCmsCore.ExtensionRouter

  @impl true
  def routes(:admin) do
    [
      {:live, "/blog", MishkaBlogWeb.Live.Admin.Dashboard.Home.Index, :index},
      {:live, "/blog/tags", MishkaBlogWeb.Live.Admin.Dashboard.Tag.Index, :index}
    ]
  end

  def routes(_type), do: []
end
```

- **`:admin`:** mounted under `/admin/dashboard` in the host's live session, behind sign-in.
- **`:admin_standalone`:** an admin page without the dashboard frame.
- **`:public`:** site pages. A page a visitor sees is a page of the site, not a route here: Mishka Blog has none.
- **`:api`:** what is not a page. Here the feeds (`MishkaBlogWeb.FeedController`); elsewhere a provider's webhook or a JSON endpoint:
  - it goes behind `ExtensionGatePlug`, so a site that switched the extension off answers 404;
  - it has no CSRF check and no session, so a `POST` route checks its own signature;
  - a path that claims an address the host owns fails to compile.

## The sidebar: `MishkaBlogWeb.SidebarMenu`

```elixir
use MishkaInstaller.Event.Hook, event: "sidebar:menus", initial: %{priority: 50}

@items Enum.map(
         [
           %{extension: :mishka_blog, key: "blog", label: gettext_noop("Mishka Blog"),
             icon: "hero-bolt", path: "/admin/dashboard/blog",
             module: MishkaBlogWeb.Live.Admin.Dashboard.Home.Index,
             group: "plugins", order: 30, permissions: @any_area,
             credit_name: "Mishka Blog", credit_url: "https://mishka.tools/cms"},
           %{extension: :mishka_blog, key: "blog.tags", label: gettext_noop("Tags"),
             path: "/admin/dashboard/blog/tags",
             module: MishkaBlogWeb.Live.Admin.Dashboard.Tag.Index,
             nav: false, permissions: @record}
         ],
         &MishkaCmsCore.Sidebar.Item.new!/1
       )

def permissions(key), do: MishkaCmsCore.Sidebar.permissions(@items, key)

@impl true
def call(%{items: items} = data), do: {:reply, %{data | items: items ++ @items}}
```

- The main entry appears under **Plugins**, and its link carries the union of the areas below it.
- A page that is not a menu link (one order, one product) is still declared, with `nav: false`, and
  lights the entry it belongs to. This is the one place its gate is written down.
- **Where an entry goes**: `parent:` is the entry it stands under, and `order:` its place among its siblings. A test that holds
  the table of the menu, with the key, the parent and the order of every entry, catches a wrong one
  (`mishka_commerce/test/mishka_commerce/areas_test.exs`).
- A page under a parent the reader may not open moves up, in the parent's place (core after 0.0.10). So a page asks
  for its own permission alone, never for its parent's too.
- **The item is the gate.** `use MishkaCmsCore.ExtensionLiveView` attaches `MishkaCmsCore.Sidebar.PageGuard`, which reads the
  permissions of the item that names the page's module. A page with no item is refused to everybody.

- Permission names follow `admin:dashboard:blog:<area>`, plus `admin:dashboard:blog:*`
  for the whole extension on the dashboard: here `post`, `comment` and `publish`, written out in `provision.ex`. For the admin
  JSON:API they are `admin:api:blog:<area>` and `admin:api:blog:*`.

## Installing on a site

- **The installer plugin.** It subscribes to `installer:extension:install` with
  `extra: [%{label:, summary:, fields: []}]`. That subscription is the whole registration: the
  install wizard and each site's install button find the extension through it.
  - It answers only `%{key: "mishka_blog", ask: :install, site_id:}`, and hands every other
    payload on untouched.
  - It puts its report in `:reports`. It never replies with the report, because every plugin on this
    event sees every call.
  - The actor rides on the payload, and `ExtensionProvision.missing(manifest, actor)` must be empty.
    With no actor, it answers only while the CMS itself is being installed.
- **A site is never set up behind anyone's back.** Mishka Blog is installed only when an admin asks
  for it. It never listens for a new site being created.
- **`MishkaBlog.Provision.manifest/0`.** It returns
  `%{app:, section:, permissions: [{name, description}], …}` plus pages, components and a snippet,
  for the extension.
- **`MishkaBlog.Provision.ensure!/3`.** It runs through
  `MishkaCmsCore.Runtime.ExtensionProvision`:
  - permission names first, then components, then pages;
  - it writes only what is missing and never updates a row, so a second run changes nothing;
  - it returns a report the admin reads.
- **Seeds.** `installer:seed` adds the parts an admin may ask for, such as `pages` and `samples`. Samples never ship in a
  production build.
- **Today's `rescue`.** The installer's `rescue` stays only because core offers only `ensure!`. It
  logs the error and gives the admin a fixed, translated message.

## An admin page

```elixir
defmodule MishkaBlogWeb.Live.Admin.Dashboard.Tag.Index do
  use MishkaCmsCore.ExtensionLiveView   # LiveView, CoreComponents, gettext, path/2, embed_templates

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, page_title: gettext("Tags"), url_state: nil)}

  @impl true
  def handle_params(params, uri, socket),
    do: {:noreply, assign(socket, :url_state, MishkaGervaz.Table.Web.UrlSync.decode(params, uri, MishkaBlog.Tag))}
end
```

- In `index.html.heex`:
  - the table is `<.live_component module={MishkaGervaz.Table.Web.Live} resource={…}
    current_user={@current_user} url_state={@url_state} />`;
  - the form is `<FormWindow.window id={…} resource={…} current_user={@current_user} />`, which asks before it
    loses what was typed (`MishkaBlogWeb.Live.Admin.Dashboard.FormWindow`; `<.modal>` asks nothing). Its own
    Cancel asks when the resource's `form` has `events MishkaBlogWeb.Live.Admin.Dashboard.CancelAsks`.
- Live updates:
  - a master user subscribes to `"<prefix>:<event>"`;
  - a site user subscribes to `"<prefix>:<site_id>:<event>"`;
  - the page subscribes only when `connected?/1`.
- Every link goes through `path(@socket, "/admin/dashboard/blog/…")`, and a new control has a
  `data-testid`.

What a page needs beyond this: [admin-pages.md](admin-pages.md).

## In the host

[mishka_cms](https://github.com/mishka-group/mishka_cms) ships with Mishka Blog, so its lines are there:

- **`config/config.exs`:** `MishkaBlog` in `config :mishka_cms, ash_domains: [...]`, and `MishkaBlogWeb` in
  `config :mishka_cms_core, extensions: [...]`, which is read for `<Web>.Routes`.
- **The JSON:API router:** `MishkaBlog` among its domains.
- **The crontab of Oban:** `MishkaBlog.Workers.PublishScheduledWorker`, each minute.
- **`mix.exs`:** the Hex release, or the checkout under `__extensions/mishka_blog` when that folder exists.
- **In this repo's `mix.exs`:** `mishka_dep(:mishka_cms_core, …)`, `mishka_dep(:mishka_gervaz, …)`, `mishka_dep(:mishka_installer, …)` and
  `mishka_dep(:mishka_slug, …)`, with the same `mishka_dep/2` helper the other extensions use.

## CMS events an extension listens on (all in use by a shipped extension)

| Event | For |
|---|---|
| `settings:register` | the settings tab |
| `dashboard:widgets` | cards on the CMS dashboard |
| `dashboard:page_parts` | parts on an admin page |
| `topbar:needs` / `topbar:search` | what needs a person in the bell; the extension's records in the search |
| `sidebar:status` | what is wrong (a failed job, a plugin that fails) |
| `doctor:checks` | the "check and repair" window |
| `activity:sources` | important events on the Activity page |
| `agent:operations` | the writes an agent receipt can be kept for |
| `runtime:page:source` | the rows a page of the site shows ([visitor-pages.md](visitor-pages.md)) |
| `runtime:translations:used_keys` | the site's words this extension reads from code ([words.md](words.md)) |

The ones Mishka Blog hears are listed at the top; its own are `blog:*`: [events-and-plugins.md](events-and-plugins.md).

## Rules

1. Nothing in core names Mishka Blog, and the host only in its config and its JSON:API router. Every link, page, setting and card
   is a plugin, so removing the package removes it all.
2. A new page means a route in `Routes` and an item in `SidebarMenu` with its permissions (`nav: false` if it is not a link).
3. A new plugin goes into its group in `Application.plugins/0`, with a comment naming the event.
4. Install is idempotent and runs only on an admin's request.
5. A new line in the host is a PR of `mishka_cms`, never a change left in a local checkout.
6. What changes a line of the sidebar's status card calls `MishkaCmsCore.Layouts.SidebarStatus.changed/1` with the site once
   the change is committed (`Ash.Changeset.after_transaction/2`, as `sidebar/3` of
   `mishka_commerce/lib/mishka_commerce/store/store_profile.ex`). Before the commit the card reads the old row and keeps it.
7. The test host in `test/support/` mirrors the CMS router and pipelines, so tests exercise real
   tenancy and permissions.
