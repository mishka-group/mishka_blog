# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

import Config

# The extension owns its own database when it is tested on its own, so it can be developed and
# released from its own repository without the CMS around it. Nothing in here reaches a dev, prod or
# published build: `config/` is outside the hex `files:` list and this file only loads under :test.
config :mishka_blog, MishkaBlog.Repo,
  username: System.get_env("POSTGRES_USER", "postgres"),
  password: System.get_env("POSTGRES_PASSWORD", "postgres"),
  hostname: System.get_env("POSTGRES_HOST", "localhost"),
  database: "mishka_blog_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 10

config :mishka_blog, ecto_repos: [MishkaBlog.Repo]

# The blog's own resources reach into accounts and runtime — a post belongs to a site and is written
# by a user — so the schema this extension tests against has to include those domains, not just its
# own. Listing them here is what makes `mix ash.codegen` emit their tables into this extension's
# migrations.
config :mishka_blog,
  ash_domains: [
    MishkaBlog,
    MishkaCmsCore.Runtime,
    MishkaCmsCore.Accounts,
    MishkaCmsCore.Notify,
    MishkaCmsCore.Mail
  ]

config :mishka_blog, MishkaBlog.TestEndpoint,
  http: [ip: {127, 0, 0, 1}, port: 4102],
  secret_key_base: String.duplicate("mishka-blog-standalone-test-secret", 2),
  pubsub_server: MishkaCmsCore.PubSub,
  server: false,
  # Without this Phoenix answers "no 500 html template defined for …ErrorView" and the real
  # exception is lost.
  render_errors: [formats: [json: MishkaBlog.TestErrorJSON], layout: false],
  live_view: [signing_salt: "mishka-blog-test-salt"]

# A fixed JWT key is fine: it signs tokens that live and die inside one test run.
config :mishka_cms_core, token_signing_secret: String.duplicate("mishka-blog-test-jwt-secret", 2)

# `ApiTenantLookupPlug` resolves the tenant from the Host header in a real request and from
# `conn.host` under this flag, because a test builds its conn rather than receiving one over a socket.
# Without it every request is answered 400 `missing_host`.
config :mishka_cms_core, env_test?: true

config :ash, policies: [show_policy_breakdowns?: true], disable_async?: true

# A message the locale has no translation for reads as its text behind a `"[<locale>] "` marker, so a
# test sees a word go through `MishkaCmsCore.Gettext` in the reader's locale without a `.po` for it.
config :mishka_cms_core, :gettext_marks_untranslated, true

# MishkaGervaz's words go through `MishkaCmsCore.Gettext`, as on a site that names its catalog, so
# core's templates read their MessageFormat 2 messages (`{$total}`) with gervaz's macros too.
config :mishka_gervaz, :gettext_backend, MishkaCmsCore.Gettext

# CLDR data for a language other than English (`MishkaCmsCore.Localized`) is downloaded into
# priv/localize/locales the first time a test reads it; CI downloads it before the suite.
config :localize, otp_app: :mishka_blog, allow_runtime_locale_download: true

# Jobs are asserted on, not run, so nothing drains a queue behind a test's back.
config :mishka_blog, Oban,
  repo: MishkaBlog.Repo,
  testing: :manual,
  queues: false,
  plugins: false

# Boot-time settings seeding announces itself over PubSub; tests neither need nor assert it.
config :mishka_cms_core, seed_announce: false

# EVERY TEST SIGNS IN FROM 127.0.0.1, so the limits the CMS ships with would throttle the suite long
# before they throttled anybody guessing a password.
config :mishka_cms_core, MishkaCmsCore.Accounts.AuthRateLimit, limit: 1_000_000

# A picture is read inline, in a process of the test BEAM, instead of a peer BEAM started for each
# upload; only a test build reads this (`MishkaCmsCore.Isolated`).
config :mishka_cms_core, MishkaCmsCore.Isolated, mode: :inline

# Hashing is the single slowest thing in a suite that creates a user per test.
config :bcrypt_elixir, log_rounds: 1

config :logger, level: :warning
config :phoenix, :plug_init_mode, :runtime

# Swoosh boots an HTTP client for real delivery and refuses to start without one. Tests neither send
# nor need it — the test adapter captures what would have been sent.
config :swoosh, api_client: false

config :mishka_cms_core, MishkaCmsCore.Mailer, adapter: Swoosh.Adapters.Test

# Email goes to the test adapter unless a test picks another provider — see `MishkaCmsCore.Mail`.
config :mishka_cms_core, mail_dev_mailbox: true, mail_default_provider: "dev_mailbox"

# mishka_installer decides whether to start its own supervision tree (Mnesia registry, event and
# compile handlers) from `MishkaInstaller.__information__().env`, so that ITS suite runs without
# them — but a dependency is built in the host's env, so a test run inherits that and every
# `Hook.call` returns its input untouched: no dashboard widgets, no settings:register, no filter
# seams. `:project_env` is the library's own override, and it is kept because it works whenever it
# is consulted.
#
# IT IS NOT ENOUGH ON ITS OWN. `__information__/0` reads `System.get_env("MIX_ENV")` BEFORE this
# key, and the choice is a compile-time branch in the dependency — so an exported `MIX_ENV` at the
# moment `deps/` was built silently wins, and a routine `mix deps.get` is all it takes.
# `MishkaCmsCore.Application` therefore supervises whatever the library left out, ahead of the first
# plugin and in every environment; see `MishkaCmsCore.Application.installer_children/0`.
config :mishka_installer, project_env: :dev

config :mishka_installer, MishkaInstaller.MnesiaRepo,
  mnesia_dir: Path.expand(".mnesia/test"),
  essential: [MishkaInstaller.Event.Event, MishkaInstaller.Installer.Installer]

# The runtime asset compilers read these even when a test never invokes the binaries; without them
# every compile logs "esbuild/tailwind version is not configured". The profile names follow
# `:"#{host_app}_js"` / `:"#{host_app}_css"` — the CMS names its own `mishka_cms_js` / `mishka_cms_css`.
config :esbuild,
  version: "0.28.2",
  mishka_blog_js: [
    args: [],
    env: %{"NODE_PATH" => Path.expand("../priv/static/temp/js_assets/node_modules", __DIR__)}
  ]

config :tailwind,
  version: "4.3.5",
  mishka_blog_css: [
    args: ~w(),
    cd: Path.expand("..", __DIR__)
  ]
