# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.MixProject do
  use Mix.Project

  @version "0.0.6"
  @source_url "https://github.com/mishka-group/mishka_blog"

  def project do
    [
      app: :mishka_blog,
      name: "Mishka Blog",
      version: @version,
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      consolidate_protocols: Mix.env() != :dev,
      aliases: aliases(),
      elixirc_paths: elixirc_paths(Mix.env()),
      description: description(),
      package: package(),
      homepage_url: "https://mishka.tools/cms/extensions/blog",
      source_url: @source_url,
      docs: [
        main: "readme",
        source_ref: "v#{@version}",
        extras: ["README.md", LICENSE: [title: "License"]],
        source_url: @source_url
      ],
      # `test/support` is compiled in the test env, where `mix ci` runs dialyzer, and it calls
      # `ExUnit` and, from `mix mishka_blog.credence`, Mix and Credence; none is in the default PLT.
      dialyzer: [plt_add_apps: [:mix, :ex_unit, :credence]]
    ]
  end

  def cli do
    [preferred_envs: [ci: :test, "mishka_blog.credence": :test]]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger],
      mod: {MishkaBlog.Application, []}
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:decimal, "~> 3.2"},
      {:sourceror, "~> 1.13"},
      {:lazy_html, "~> 0.1.17", only: :test},
      # The core's Heroicons catalogue (`MishkaCmsCore.Runtime.Authoring.Icons.Heroicons`) reads
      # these SVGs at compile time, out of the deps of the project being built. A host brings its own
      # copy, so this one serves only this library's own suite, and it is never a requirement of the
      # Hex package.
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1,
       only: [:dev, :test]},
      {:open_api_spex, "~> 3.22 and >= 3.22.4"},
      {:ash_paper_trail, "~> 0.8.1"},
      {:ash_archival, "~> 2.0 and >= 2.0.5"},
      {:ash_postgres, "~> 2.16"},
      {:ash_oban, "~> 0.10.3"},
      {:ash_json_api, "~> 1.8"},
      {:ash_phoenix, "~> 2.3 and >= 2.3.27"},
      {:ash, "~> 3.42"},
      {:html_sanitize_ex, "~> 1.5 and >= 1.5.6"},
      # The RSS and Atom feeds (`MishkaBlog.Feeds.Renderer`) are written with it.
      {:xml_builder, "~> 2.4 and >= 2.4.1"},
      {:makeup, "~> 1.2 and >= 1.2.3"},
      {:makeup_elixir, "~> 1.0 and >= 1.0.1"},
      {:makeup_eex, "~> 2.0 and >= 2.0.2"},
      {:makeup_erlang, "~> 1.1"},
      {:makeup_html, "~> 1.0"},
      {:makeup_json, "~> 1.0"},
      {:makeup_diff, "~> 0.1.1"},
      {:makeup_sql, "~> 0.1.3"},
      {:makeup_ts, "~> 0.2.2"},
      {:makeup_css, "~> 0.2.3"},
      {:oban, "~> 2.24 and >= 2.24.3"},
      mishka_dep(:mishka_installer, "~> 0.1.19"),
      {:guarded_struct, "~> 0.1.12"},
      mishka_dep(:mishka_cms_core, "~> 0.0.10"),
      mishka_dep(:mishka_gervaz, "~> 0.0.15"),
      mishka_dep(:mishka_slug, "~> 0.0.5"),
      # TODO: drop override after igniter_css/igniter_js release with igniter ~> 0.9
      {:igniter, "~> 0.9", override: true},
      # TODO: drop override after ash_authentication allows bcrypt_elixir ~> 4.0
      {:bcrypt_elixir, "~> 4.0", override: true},
      {:credo, "~> 1.7 and >= 1.7.19", only: [:dev, :test], runtime: false},
      {:sobelow, "~> 0.20.0", only: [:dev, :test], runtime: false},
      {:mix_audit, "~> 2.1 and >= 2.1.5", only: [:dev, :test], runtime: false},
      {:jump_credo_checks, "~> 0.7.1", only: [:dev, :test], runtime: false},
      {:ex_slop, "~> 0.4.5", only: [:dev, :test], runtime: false},
      {:ex_dna, "~> 1.6", only: [:dev, :test], runtime: false},
      # `mix mishka_blog.credence` (test/support/mix/tasks) runs its pattern rules.
      {:credence, "~> 0.8.1", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4 and >= 1.4.9", only: [:dev, :test], runtime: false},
      # `mix hex.publish` builds the docs with it.
      {:ex_doc, "~> 0.40.5", only: :dev, runtime: false}
    ]
  end

  # A Mishka package is its sibling checkout `../<name>` when there is one, and its Hex release
  # otherwise. Only a git checkout counts, so the copy Mix fetched into a host's `deps/` never does,
  # and a `hex.*` task (`mix hex.build`, `mix hex.publish`) always takes Hex, as a package must.
  defp mishka_dep(name, requirement) do
    sibling? =
      File.dir?(Path.expand("../#{name}/.git", __DIR__)) and
        not Enum.any?(System.argv(), &String.starts_with?(&1, "hex."))

    case sibling? do
      true -> {name, path: "../#{name}"}
      false -> {name, requirement}
    end
  end

  defp description() do
    "A multi-author blog engine for Mishka CMS, built with Elixir and Phoenix LiveView."
  end

  # `priv/cms_ui_kits` AND NOTHING ELSE UNDER `priv`. The bundle is the extension's live components —
  # `MishkaBlog.Kit.bundle_path/0` reads it out of `:code.priv_dir/1`, so leaving it behind pointed a
  # hex install at a file that does not exist and gave that site no blog components at all. The rest
  # of `priv` is generated by `mix ash.codegen` for the standalone test database, including tables
  # this extension does not own, so publishing it would ship someone else's schema.
  # `config` and `test` are absent for the same reason — they exist only to run the suite on its own.
  defp package() do
    [
      licenses: ["Apache-2.0"],
      maintainers: ["Shahryar Tavakkoli"],
      files: ~w(lib priv/cms_ui_kits .formatter.exs mix.exs LICENSE README*),
      links: %{
        "Mishka Blog" => "https://mishka.tools/cms/extensions/blog",
        "Official document" => "https://mishka.tools/cms/extensions/blog/docs",
        "GitHub" => @source_url,
        "Sponsor" => "https://github.com/sponsors/mishka-group",
        "Contributors" => "#{@source_url}/graphs/contributors"
      }
    ]
  end

  defp aliases() do
    [
      test: ["ash.setup --quiet", "test"],
      setup: "ash.setup",
      ci: [
        # First: after `compile` Mix has pruned its code path and the Hex archive's task is gone.
        "hex.audit",
        "compile --warnings-as-errors",
        "format --check-formatted",
        "credo --strict",
        "mishka_blog.credence",
        "sobelow --config",
        "deps.audit",
        "dialyzer",
        # The 28 left are Ash DSL and Gervaz declarations that repeat by design; a new clone fails.
        "ex_dna --max-clones 28",
        "test"
      ]
    ]
  end

  defp elixirc_paths(:test),
    do: elixirc_paths(:dev) ++ ["test/support"]

  defp elixirc_paths(_),
    do: ["lib"]
end
