# TODO

- [ ] The lock keeps `localize` at 1.11.x: the released mishka_cms_core writes dates in English with localize 1.12+. Do not run `mix deps.update localize` (or `--all` without checking the dates tests) until a mishka_cms_core release reads `matched_locale_id`; then raise blog's `mishka_cms_core` requirement to that release and update the lock from Hex. Tracked in [mishka-group/mishka_cms_core#183](https://github.com/mishka-group/mishka_cms_core/pull/183).
- [ ] The shared checks of my-ai-project-setup (its own Credo checks, its Credence task, the policy check, the usage-rules links, recon and erlfmt as dependencies) are not here yet; then docs/guardrails.md gets their rows.
- [ ] A `before_` event does not refuse when its plugin raises or cannot run (hard rule 26): the core's `PluginBeforeHook` does that only for `event: :save`. It concerns `blog:blog_post:before_create` and `blog:comment:before_create_public`.
- [ ] `MishkaBlog.AgentRules` is there for the released mishka_cms_core, which reads no `on:` in an agent's rule yet: raise the requirement to the release that has mishka-group/mishka_cms_core#265, then drop the module and the `@tag skip` in `site_links_test.exs`.
- [ ] No step emits telemetry of its own yet (hard rule 20): the feeds, the flush of the views and the scheduled publish are the first ones worth watching.
- [ ] The Analytics page has a table and a form written by hand (hard rule 6): `lib/mishka_blog_web/live/admin/dashboard/analytics/`.
- [ ] Two `defstruct`s stand outside guarded_struct (hard rule 13): `lib/mishka_blog/page_source.ex` and `lib/mishka_blog/resources/__preparations/reader_locks.ex`.
- [ ] The views and Analytics count a day in UTC, not in the site's time zone.
- [ ] bcrypt_elixir (`mix.exs`): raise to ~> 4.0 after ash_authentication allows bcrypt_elixir ~> 4.0
- [ ] `MishkaBlogWeb.Live.Admin.Dashboard.FormWindow` answers a held link itself: take `MishkaCmsCoreWeb.Live.Admin.Leave` once a `mishka_cms_core` with it is on Hex, and drop `leaving/3`, `decided/2` and the guard.
- [ ] `MishkaBlogWeb.Live.Admin.Dashboard.CancelAsks` is there for the released mishka_cms_core: name `MishkaCmsCoreWeb.Live.Admin.CancelAsks` in every form once a release has it, and drop this one with its clause in `FormWindow`
