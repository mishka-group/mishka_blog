# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.ProvisionTest do
  @moduledoc """
  What a site is given when it is provisioned, and — the half that matters more — what it is never
  given twice.

  `MishkaBlog.Provision.ensure!/2` is reached from two screens that can both run at any moment: the install
  wizard, for the extensions an operator ticked, and a button an admin can press as often as they
  like — both through `installer:extension:install`. So
  every case here is written around the second run: the components and pages a site already has must
  come through it untouched, including the ones an admin edited, archived or replaced.

  The sidebar snippet is not written here. The core keeps no snippet of its own: the run hands it to
  whichever visual editor the host installed, on `runtime:provision:snippets`, and the editor saves
  it once per site. This suite has no editor, so a run reports no snippet; where a case is about what
  the blog hands an editor, `MishkaBlog.Test.Plugins.ProvisionSnippetSaved` stands in for one.

  The templates are not rendered here. `Page :master_create` compiles every one of them through
  `Validations.PageCodeCompiles` before it writes the row, so a sample page that does not compile
  fails these tests at the moment it is created; what the components then draw is
  `MishkaBlog.LiveComponentsRenderTest`.
  """
  use MishkaBlog.DataCase, async: false

  import ExUnit.CaptureLog

  alias MishkaBlog.Plugins.{Installer, PageFrame, Seed}
  alias MishkaBlog.Provision
  alias MishkaBlog.Test.Plugins.ProvisionSnippetSaved
  alias MishkaCmsCore.Install
  alias MishkaCmsCore.Install.{Bootstrap, Extensions}
  alias MishkaCmsCore.Runtime.Component
  alias MishkaCmsCore.Runtime.ExtensionProvision
  alias MishkaCmsCore.Runtime.Helpers
  alias MishkaCmsCore.Runtime.Languages
  alias MishkaCmsCore.Runtime.Media
  alias MishkaCmsCore.Runtime.Page
  alias MishkaCmsCore.Runtime.PageProvision
  alias MishkaCmsCore.Runtime.SiteLayout
  alias MishkaCmsCore.Runtime.States.SiteState
  alias MishkaCmsCore.Test.Installer, as: TestInstaller
  alias MishkaInstaller.Event.{Event, EventHandler}

  require Ash.Query

  @moduletag :integration

  # THE EVENT THE PLUGIN ITSELF DECLARES, not one spelled out again here. Spelling it out would
  # test the event compiler and leave the one thing that can silently drift — whether this plugin is
  # listening where the installer fires — asserted by nothing.
  @event Installer.config(:__event__)

  setup do
    name = "provisiontown#{System.unique_integer([:positive])}"
    {:ok, site: create_site!(name: name, host: "#{name}.test", active: true)}
  end

  defp components(site), do: rows(Component, :read_any, site)
  defp archived_components(site), do: rows(Component, :master_archived, site)
  defp pages(site), do: rows(Page, :read_any, site)

  defp rows(resource, action, site) do
    resource
    |> Ash.Query.for_read(action, %{}, authorize?: false)
    |> Ash.Query.filter(site_id == ^site.id)
    |> Ash.read!(page: [limit: 100])
    |> then(& &1.results)
  end

  defp component(site, name), do: Enum.find(components(site), &(&1.name == name))

  # The `{key, language}` rows the site holds for `keys`, sorted.
  defp registered(site, keys) do
    MishkaCmsCore.Runtime.Translation
    |> Ash.Query.for_read(:read_any, %{}, authorize?: false)
    |> Ash.Query.filter(key in ^keys and site_id == ^site.id)
    |> Ash.read!(authorize?: false, page: false)
    |> Enum.map(&{&1.key, &1.language})
    |> Enum.sort()
  end

  defp page(site, path), do: Enum.find(pages(site), &(&1.path == path))

  # A VISUAL EDITOR ON THE SNIPPET'S EVENT, for the length of the test. The suite has none of its
  # own: the snippet is the editor's to save, and the core answers `snippets: []` without one.
  defp with_an_editor do
    TestInstaller.register!(ProvisionSnippetSaved, "runtime:provision:snippets")
  end

  # THE CALLS A STORED TEMPLATE MAKES, as the templates are written: `<.component …/>` with one
  # attribute per line, which is what lets a key be taken from the start of a line and never out of
  # the middle of somebody's `empty_text`. The dispatch's own keys are not the component's
  # attributes — `LiveViewHelpers.component/1` reads `component_name` and `site` and drops them, and
  # `id` is LiveView's.
  defp component_calls(source) do
    ~r|<\.component\b(.*?)/>|s
    |> Regex.scan(source)
    |> Enum.map(fn [_whole, call] ->
      [_all, name] = Regex.run(~r/component_name="([^"]+)"/, call)

      given =
        ~r/^\s*([a-z_][a-z0-9_]*)=(.*)$/m
        |> Regex.scan(call)
        |> Enum.map(fn [_whole, key, value] -> {key, written_as(value)} end)
        |> Enum.reject(fn {key, _value} -> key in ~w(component_name site id) end)

      {name, given}
    end)
  end

  defp component_keys(source),
    do:
      Enum.map(component_calls(source), fn {name, given} ->
        {name, Enum.map(given, &elem(&1, 0))}
      end)

  # How a value is written, which for a base is half of what it means: a `"literal"` is stored in the
  # page and reaches the component as it stands, while an `{expression}` is HEEx and is evaluated per
  # request against that request's assigns. Anything else is neither, and is handed back as it was so
  # the rule refusing it can say what it found.
  defp written_as(~s(") <> rest), do: {:literal, String.trim_trailing(rest, ~s("))}
  defp written_as("{" <> rest), do: {:expression, String.trim_trailing(rest, "}")}
  defp written_as(other), do: {:neither, other}

  # Every page this module writes, and the snippet, by the name to put in a failure message. The
  # snippet is the markup the run hands an editor for this site, the manifest's own function applied
  # to the site's name, since no editor here saves it.
  defp templates(site) do
    Enum.map(pages(site), &{&1.path, &1.template}) ++
      [{Provision.snippet_name(), Provision.manifest().snippet.source.(site.name)}]
  end

  # Both spellings, for the reason `ComponentCompiler.declared_keys/1` takes both: a declaration is a
  # map that has been through JSON and through Ash's own casting.
  # credo:disable-for-next-line ExSlop.Check.Warning.DualKeyAccess
  defp attr_name(attr), do: to_string(attr["name"] || attr[:name])

  # THE BLOG'S OWN WORDS ARE TRANSLATABLE. Its headings ask `t/1` for their text, so `/he/blog` reads
  # Hebrew once somebody writes it — and creating the pages registers the words, so they are
  # waiting in Translations the moment the blog is installed. The words of the bar under the header
  # are asked for by `MishkaBlog.Plugins.PageFrame`, not by a template, so provisioning registers
  # those itself.
  describe "the blog's words" do
    test "every heading asks t/1, none is written in English", %{site: site} do
      Provision.ensure!(site)
      templates = site |> templates() |> Enum.map_join("\n", &elem(&1, 1))

      for word <- [
            "Categories",
            "Tags",
            "People",
            "Latest posts",
            "Recent posts",
            "Search",
            "Posts by %{name}",
            "The people behind it",
            "Teams",
            "Members",
            "Writers",
            "Comments",
            "Keep reading"
          ] do
        assert templates =~ ~s|t("#{word}")|, "#{word} is not asked of t/1"
      end

      refute templates =~ ~s(heading="), "a heading is still written in English"
    end

    test "are registered in the site's languages when the pages are created", %{site: site} do
      on_exit(fn ->
        MishkaCmsCore.Runtime.States.SettingsState.delete(site.id, "site.languages")
      end)

      {:ok, _} = MishkaCmsCore.Settings.put("site.languages", ["en", "he"], site_id: site.id)

      Provision.ensure!(site)

      languages =
        MishkaCmsCore.Runtime.Translation
        |> Ash.Query.for_read(:read_any, %{}, authorize?: false)
        |> Ash.Query.filter(key == "Categories" and site_id == ^site.id)
        |> Ash.read!(authorize?: false, page: false)
        |> Enum.map(& &1.language)
        |> Enum.sort()

      assert languages == ["en", "he"]
    end

    test "registers the words of the bar in each language, and keeps what a translator wrote",
         %{site: site} do
      on_exit(fn ->
        MishkaCmsCore.Runtime.States.SettingsState.delete(site.id, "site.languages")
      end)

      {:ok, _} = MishkaCmsCore.Settings.put("site.languages", ["en", "he"], site_id: site.id)
      words = PageFrame.words()

      assert Enum.sort(words) == ["Blog", "Categories", "People", "Posts", "Tags"]
      assert registered(site, words) == []

      Provision.ensure!(site)

      assert registered(site, words) ==
               for(word <- Enum.sort(words), language <- ["en", "he"], do: {word, language})

      {:ok, _} =
        MishkaCmsCore.Runtime.Translation
        |> Ash.Query.for_read(:read_any, %{}, authorize?: false)
        |> Ash.Query.filter(key == "Posts" and language == "he" and site_id == ^site.id)
        |> Ash.read_one!(authorize?: false)
        |> Ash.Changeset.for_update(:update, %{value: "פוסטים"}, authorize?: false)
        |> Ash.update(authorize?: false)

      Provision.ensure!(site)

      assert Enum.sort(registered(site, words)) ==
               for(word <- Enum.sort(words), language <- ["en", "he"], do: {word, language})

      assert Ash.read_one!(
               Ash.Query.filter(
                 MishkaCmsCore.Runtime.Translation,
                 key == "Posts" and language == "he" and site_id == ^site.id
               ),
               authorize?: false
             ).value == "פוסטים"
    end
  end

  describe "the post count of the cards" do
    @count_key "%{count} posts"

    test "has an English row that says 1 post and 5 posts, kept when a translator changed it",
         %{site: site} do
      assert registered(site, [@count_key]) == []

      Provision.ensure!(site)
      _cache = :sys.get_state(MishkaCmsCore.Runtime.States.TranslationsState)
      :ok = MishkaCmsCore.Runtime.Translations.put_site(site.id)

      assert registered(site, [@count_key]) == [{@count_key, "en"}]

      for {count, words} <- [{0, "0 posts"}, {1, "1 post"}, {2, "2 posts"}, {5, "5 posts"}] do
        assert unmarked(MishkaCmsCore.Runtime.Translations.translate(@count_key, count: count)) ==
                 words
      end

      row = count_row(site)

      {:ok, _} =
        row
        |> Ash.Changeset.for_update(:master_update, %{value: "{$count} items"}, authorize?: false)
        |> Ash.update(authorize?: false)

      Provision.ensure!(site)

      assert count_row(site).value == "{$count} items"
    end

    test "is written only for a site that publishes in English", %{site: site} do
      on_exit(fn ->
        MishkaCmsCore.Runtime.States.SettingsState.delete(site.id, "site.languages")
      end)

      {:ok, _} = MishkaCmsCore.Settings.put("site.languages", ["he"], site_id: site.id)

      Provision.ensure!(site)

      assert registered(site, [@count_key]) == [{@count_key, "he"}]
      assert count_row(site) == nil
    end

    defp count_row(site) do
      MishkaCmsCore.Runtime.Translation
      |> Ash.Query.for_read(:read_any, %{}, authorize?: false)
      |> Ash.Query.filter(key == ^@count_key and language == "en" and site_id == ^site.id)
      |> Ash.read_one!(authorize?: false)
    end
  end

  describe "the first run" do
    # THE BLOG'S OWN PERMISSION NAMES ARRIVE WITH IT, as its components do, and not with
    # the core install: the first site's run creates them, and every later site finds them.
    test "creates the blog's permission names, and another site's run creates none", %{
      site: site
    } do
      names = Enum.map(Provision.manifest().permissions, &elem(&1, 0))

      assert names != []
      assert stored_permissions(names) == []

      assert Provision.ensure!(site).permissions == names
      assert Enum.sort(stored_permissions(names)) == Enum.sort(names)

      assert Provision.ensure!(create_site!()).permissions == []
    end

    test "installs every component the bundle ships, scoped to this site", %{site: site} do
      report = Provision.ensure!(site)

      assert Enum.sort(report.components) == Enum.sort(Provision.component_names())

      for name <- Provision.component_names() do
        found = component(site, name)

        assert found, "#{name} was not installed"
        assert found.site_id == site.id
      end
    end

    test "creates the sample pages, every one of them in the blog section", %{site: site} do
      report = Provision.ensure!(site)

      assert report.pages == Provision.page_paths()

      for path <- Provision.page_paths() do
        found = page(site, path)

        assert found, "#{path} was not created"
        assert found.section == "blog"
        assert found.site_id == site.id
        assert found.active == true
      end
    end

    # THE PAGE SAYS WHAT IT SHOWS, so its SEO is the record's whatever path it is later given.
    # THE HEADER, THE LANGUAGE SWITCHER AND THE FOOTER ARE THE LAYOUT'S, so a page of the blog draws
    # none of them and is given the layout the site's own pages hang on. A site installed without
    # starter content has none, and its pages are written with no layout rather than with a wrong one.
    test "hangs every page on the site's site-main layout when it has one", %{site: site} do
      layout = create_layout!(site_id: site.id, name: "site-main")
      create_layout!(site_id: site.id, name: "another")

      Provision.ensure!(site)

      assert Enum.map(Provision.page_paths(), &page(site, &1).layout_id) ==
               List.duplicate(layout.id, length(Provision.page_paths()))
    end

    test "writes the pages with no layout when the site has no site-main", %{site: site} do
      create_layout!(site_id: site.id, name: "another")

      Provision.ensure!(site)

      assert Enum.map(Provision.page_paths(), &page(site, &1).layout_id) ==
               List.duplicate(nil, length(Provision.page_paths()))
    end

    test "marks each page that shows a record with the kind it shows", %{site: site} do
      Provision.ensure!(site)
      paths = Provision.item_paths()

      assert page(site, paths.post).extra["record"] == "blog:post"
      assert page(site, paths.category).extra["record"] == "blog:category"
      assert page(site, paths.tag).extra["record"] == "blog:tag"
      assert page(site, paths.author).extra["record"] == "blog:author"
      assert page(site, paths.team).extra["record"] == "blog:team"
      assert page(site, "/:lang/blog").extra["record"] == "blog:home"
      assert page(site, "/:lang/blog/people").extra["record"] == "blog:people"

      # EVERY KIND THE BLOG NAMES HAS A PAGE OF ITS OWN HERE, so none of them is offered to an
      # editor with nowhere to be shown.
      kinds = Enum.map(MishkaBlog.Plugins.PageRecords.types(site.id), & &1.id)

      shown =
        for path <- Provision.page_paths(),
            record = (page(site, path).extra || %{})["record"],
            is_binary(record),
            do: record

      assert Enum.sort(kinds) ==
               [
                 "blog:author",
                 "blog:category",
                 "blog:home",
                 "blog:people",
                 "blog:post",
                 "blog:tag",
                 "blog:team"
               ]

      assert Enum.sort(shown) == Enum.sort(kinds)
    end

    # A PAGE DRAWS STRAIGHT INTO THE LAYOUT'S COLUMN. The header, the bar under it, the footer, the
    # language switcher and the dark-mode toggle are the `site-main` layout's, and so are the column's
    # width and its gutters (`MishkaCmsCore.Runtime.SiteLayout`): a page that drew a bar of its own
    # would show the blog's name twice, and one that drew a container of its own would double the
    # gutters and set the page narrower than the header above it.
    test "draws every page with no chrome and no outer container of its own", %{site: site} do
      Provision.ensure!(site)

      for path <- Provision.page_paths() do
        template = page(site, path).template

        for tag <- ["<header", "<main", "<footer", "min-h-screen", "blog-sidebar"] do
          refute template =~ tag, "#{path} draws #{tag}, which is the layout's"
        end

        for bar <- ["blog-section-nav", ~s(aria-current="page"), "<nav"] do
          refute template =~ bar, "#{path} draws #{bar}, the bar the layout draws from the plugin"
        end

        for container <- ["mx-auto", "max-w-[1160px]", "1160px"] do
          refute template =~ container, "#{path} draws #{container}, which is the layout's"
        end

        # the elements the page begins with, at the left edge of the template
        for [opening] <- Regex.scan(~r/^<(?:div|section|article|aside)\b[^>]*>/m, template),
            [_whole, classes] <- Regex.scan(~r/\bclass="([^"]*)"/, opening) do
          refute classes =~ ~r/(?:^|\s)(?:mx-|max-w-|min-w-|w-screen|container)/,
                 "#{path} begins with a box that sets its own width: #{classes}"

          refute classes =~ ~r/(?:^|\s)(?:px|ps|pe|pl|pr)-/,
                 "#{path} begins with a box that sets its own side padding: #{classes}"
        end
      end

      people = page(site, "/:lang/blog/people").template

      assert people =~ "<h1"
      assert people =~ ~s|t("The people behind it")|
      refute people =~ ~s|heading={t("People")}|, "the block would head the page a second time"
    end

    # THE ROOMS A PAGE KEEPS ARE ITS OWN: the room above its first section, which the layout cannot
    # know, so the list pages begin with the design's `pt-16` and the home with the same.
    test "gives a page the room above its first section and nothing at its sides", %{site: site} do
      Provision.ensure!(site)

      assert page(site, "/:lang/blog").template =~ ~r/\A<section class="[^"]*\bpt-16\b/
      assert page(site, "/:lang/blog/people").template =~ ~r/\A<section class="[^"]*\bpt-16\b/
    end

    # WHO WRITES THE BLOG HAS PAGES TOO: a blogger's, a team's, and everybody at once, each drawn by
    # the block that reads it and linking to the others under the language capture.
    test "gives a blogger, a team and everybody who writes a page of their own", %{site: site} do
      Provision.ensure!(site)
      paths = Provision.item_paths()

      assert paths.author == "/:lang/blog/author/:slug"
      assert paths.team == "/:lang/blog/team/:slug"

      for {path, block} <- [
            {paths.author, "blog-author-profile"},
            {paths.team, "blog-team-profile"},
            {"/:lang/blog/people", "blog-people"}
          ] do
        calls = component_calls(page(site, path).template)
        assert Enum.any?(calls, &(elem(&1, 0) == block)), "#{path} does not draw #{block}"
      end

      {"blog-people", given} =
        Enum.find(
          component_calls(page(site, "/:lang/blog/people").template),
          &(elem(&1, 0) == "blog-people")
        )

      # A blogger and a team are linked at the site's own page for one, wherever it is.
      refute Enum.any?(given, fn {name, _value} -> String.ends_with?(name, "_base") end)

      assert page(site, paths.author).template =~
               ~s|site_path("/:lang/blog/people", @page.language)|

      assert page(site, paths.team).template =~
               ~s|site_path("/:lang/blog/people", @page.language)|
    end

    # A PAGE IS ONE ROW FOR EVERY LANGUAGE. `:lang` is a capture the resolver fills from the URL and
    # `MishkaCmsCore.Runtime.Languages` admits only the site's own languages into — so six rows serve
    # a site publishing in five languages, and a template reads which one it was asked for.
    test "as pattern pages, so one row answers every language the site publishes in", %{
      site: site
    } do
      Provision.ensure!(site)

      for path <- Provision.page_paths() do
        assert String.starts_with?(path, "/:lang/"),
               "#{path} pins a language, so the site's other languages have no blog"
      end

      assert page(site, "/:lang/blog").template =~ "@page.language"
    end

    # AN ATTRIBUTE A COMPONENT DOES NOT DECLARE IS AN ERROR NOWHERE. `ComponentCompiler` splits what
    # a page passes by the component's own declarations and sweeps everything else into its global
    # attr, which the template renders onto its root element — so `language={@page.language}` handed
    # to a component declaring no `language` becomes `language="he"` in the public HTML, the helper
    # reading it is given nil, and the page still draws. A rename in the bundle, or a typo here, is
    # therefore silent in every other test: a page renders, and does the older thing.
    #
    # This is the one place the two halves are held together, and it can only hold the halves in this
    # checkout — a site that already has the components keeps the ones it has (see the moduledoc).
    test "hands each component only attributes that component declares", %{site: site} do
      Provision.ensure!(site)

      declared =
        Map.new(components(site), fn component ->
          {component.name, MapSet.new(component.attrs, &attr_name/1)}
        end)

      for {where, source} <- templates(site) do
        calls = component_keys(source)

        assert calls != [],
               "no component call was read out of #{where}, so nothing is asserted of it"

        for {name, given} <- calls, key <- given do
          assert Map.has_key?(declared, name),
                 "#{where} draws #{name}, which the bundle does not ship"

          assert MapSet.member?(declared[name], key),
                 "#{where} hands #{name} an undeclared #{key}, which nothing reads"
        end
      end
    end

    # THE ONE WAY A LINK BASE MAY BE WRITTEN, held to for every call rather than for the ones
    # somebody remembered. A `*_base` is a path a component appends a row's slug to and fills the
    # `lang` segment of from THAT ROW's language, so it is a literal carrying the capture: written
    # with the reader's own language in it every translation of a post is offered under the language
    # the reader is leaving, and written with no language in it at all the link is a path this site
    # has no page at. `base` is the opposite and has to be this page's real URL, because it is what a
    # pager writes to the address bar — so it is the address `site_path/2` builds from the page's own
    # language, at the place the site's URL mode puts it.
    #
    # Which names those are is read off the components, so a base added to the bundle is covered here
    # the day it arrives rather than the day somebody remembers this test. The capture is looked for
    # as the literal `:lang` segment rather than through `Languages.captures?/1`, which is a question
    # about a page's PATH and admits `*lang` as well: `slug_href/4` in the bundle fills a base as a
    # pattern of `:name` segments, and a base is written in that one spelling.
    test "builds every link base from the language capture and every URL from the page", %{
      site: site
    } do
      Provision.ensure!(site)
      capture = ":" <> Languages.capture()

      bases =
        for component <- components(site),
            attr <- component.attrs,
            name = attr_name(attr),
            name == "base" or String.ends_with?(name, "_base"),
            into: MapSet.new(),
            do: name

      checked =
        for {where, source} <- templates(site),
            {name, given} <- component_calls(source),
            {key, value} <- given,
            MapSet.member?(bases, key) do
          case key do
            "base" ->
              assert {:expression, expression} = value,
                     "#{where} writes #{name}'s base as #{inspect(value)}, and a pager's URL is this page's own"

              assert expression =~ ~r/^site_path\(/,
                     "#{where} writes #{name} a pager URL the site's URL mode does not build: #{expression}"

              assert expression =~ "@page.language",
                     "#{where} writes #{name} a base holding no language of its own: #{expression}"

            _link_base ->
              assert {:literal, literal} = value,
                     "#{where} writes #{name}'s #{key} as #{inspect(value)}, and a link base is the same path on every request"

              assert capture in String.split(literal, "/"),
                     "#{where} hands #{name} a #{key} of #{literal}, which cannot lead to another language's edition"
          end

          key
        end

      assert checked != [],
             "no base was read out of the sample pages, so this asserts nothing of them"
    end

    # AND EVERY URL WRITTEN OUT BY HAND IS ONE OF THE PAGES THIS MODULE CREATES. A base names a row's
    # address and the rule above holds it to the capture; the pagers' and the header's URLs are the
    # other kind — they name a PAGE — so one that has drifted from the path it was copied from is a
    # link to the 404 with nothing in this suite to notice it. Read as the pattern `site_path/2` is
    # handed, which is the form the page definitions themselves are in.
    test "writes no URL of its own that it does not also create a page at", %{site: site} do
      Provision.ensure!(site)
      paths = Enum.map(Provision.page_paths(), &String.split(&1, "/", trim: true))

      written =
        for {where, source} <- templates(site),
            [_whole, address] <- Regex.scan(~r/site_path\("([^"]*)"/, source) do
          assert Enum.any?(paths, &List.starts_with?(&1, String.split(address, "/", trim: true))),
                 "#{where} links #{address}, which is no page this module creates"

          address
        end

      assert written != [],
             "no URL was read out of the sample pages, so this asserts nothing of them"
    end

    test "hands the sidebar to the page editor as a snippet", %{site: site} do
      with_an_editor()

      report = Provision.ensure!(site)

      assert report.snippets == [Provision.snippet_name()]

      assert_received {:snippet_offered, offered}
      assert offered.app == :mishka_blog
      assert offered.snippet.name == Provision.snippet_name()
      assert offered.snippet.source =~ "blog-tag-cloud"
      assert offered.site_id == site.id
      assert offered.site_name == site.name
    end

    test "reports no snippet without an editor, and gives the site the rest", %{site: site} do
      report = Provision.ensure!(site)

      assert report.snippets == []
      assert length(report.pages) == length(Provision.page_paths())
      assert length(components(site)) == length(Provision.component_names())
    end

    test "takes a site id as well as the record", %{site: site} do
      report = Provision.ensure!(site.id)

      assert length(report.pages) == length(Provision.page_paths())
      assert length(components(site)) == length(Provision.component_names())
    end

    test "says so rather than half-provisioning a site that is not there" do
      assert_raise ArgumentError, ~r/no site/, fn ->
        Provision.ensure!(Ash.UUID.generate())
      end
    end
  end

  describe "running it again" do
    setup %{site: site} do
      Provision.ensure!(site)
      :ok
    end

    test "creates nothing at all, and says every page is already there", %{site: site} do
      report = Provision.ensure!(site)

      assert %{components: [], pages: [], snippets: []} = report

      assert Enum.map(report.skipped_pages, & &1.path) == Provision.page_paths()

      assert length(components(site)) == length(Provision.component_names())
      assert length(pages(site)) == length(Provision.page_paths())
    end

    # THE REASON THE WHOLE MODULE IS WRITTEN THE WAY IT IS. `UiKitHandler.install_kit!/2` upserts, so
    # a second install of a name the site already has would overwrite the admin's work with the
    # bundle's copy and say nothing about it.
    test "keeps an edit an admin made to a component", %{site: site} do
      before = component(site, "blog-post-list")

      {:ok, edited} =
        Ash.update(before, %{template: ~S(<div id={@id}>mine</div>)},
          action: :master_update,
          authorize?: false,
          tenant: site.id
        )

      assert Provision.ensure!(site).components == []

      after_second = component(site, "blog-post-list")
      assert after_second.id == edited.id
      assert after_second.template == ~S(<div id={@id}>mine</div>)
    end

    test "keeps a page an admin rewrote", %{site: site} do
      before = page(site, "/:lang/blog")

      {:ok, edited} =
        Ash.update(before, %{template: ~S(<div>my own blog home</div>)},
          action: :master_update,
          authorize?: false,
          tenant: site.id
        )

      assert Provision.ensure!(site).pages == []

      after_second = page(site, "/:lang/blog")
      assert after_second.id == edited.id
      assert after_second.template == ~S(<div>my own blog home</div>)
    end

    # AND THE ONE CASE WHERE THAT EDIT CAN ACTUALLY BE LOST. Every other case here runs the
    # installer with nothing missing, where it is never called at all — so `selection:` decides
    # nothing and could be deleted without a test noticing. A site missing ONE name is where it
    # decides everything: `install_kit!/2` upserts every component of the bundle it is handed, so
    # without the selection the five rows that are already there are written over on the way to the
    # one that is not. A bundle that grows a component, or a row somebody deleted outright, is how a
    # site gets here.
    test "installs the one component that is missing and writes over none of the others", %{
      site: site
    } do
      gone = component(site, "blog-tag-cloud")
      mine = component(site, "blog-post-list")

      :ok =
        Ash.destroy!(gone, action: :master_permanent_destroy, authorize?: false, tenant: site.id)

      {:ok, _edited} =
        Ash.update(mine, %{template: ~S(<div id={@id}>mine</div>)},
          action: :master_update,
          authorize?: false,
          tenant: site.id
        )

      assert Provision.ensure!(site).components == ["blog-tag-cloud"]

      assert component(site, "blog-tag-cloud"), "the component that was gone was not installed"

      assert component(site, "blog-post-list").template == ~S(<div id={@id}>mine</div>),
             "the installer wrote the bundle's copy over an edit the admin made"
    end

    # ARCHIVING IS AN ANSWER, not an absence. The installer skips an archived row rather than
    # reviving it, so re-offering the name would report an install that did not happen — and the
    # admin who archived it would find it back in the palette.
    test "leaves a component the admin archived where they put it", %{site: site} do
      archived = component(site, "blog-tag-cloud")
      :ok = Ash.destroy!(archived, action: :master_destroy, authorize?: false, tenant: site.id)

      assert Provision.ensure!(site).components == []

      refute component(site, "blog-tag-cloud"), "an archived component came back as a new row"
      assert Enum.any?(archived_components(site), &(&1.name == "blog-tag-cloud"))
    end
  end

  describe "a path that is not free" do
    test "is left to whoever holds it, and the rest are still created", %{site: site} do
      taken = List.last(Provision.page_paths())

      mine =
        create_page!(
          site_id: site.id,
          path: taken,
          template: ~S(<div>mine</div>)
        )

      report = Provision.ensure!(site)

      refute taken in report.pages
      assert length(report.pages) == length(Provision.page_paths()) - 1
      assert page(site, taken).id == mine.id
      assert page(site, taken).template == ~S(<div>mine</div>)

      assert [held] = report.skipped_pages
      assert held.path == taken
      assert unmarked(PageProvision.note(held)) =~ ~s(its path "#{taken}" is taken)
    end

    # AN ARCHIVED PAGE COUNTS AS HOLDING ITS PATH, which is stricter than the index: that one is
    # partial on `(archived_at IS NULL)` and would take the write. A site that took it would hold a
    # second page at an address it has already used, and the archived one could never come back.
    test "counts a page the admin archived as holding it", %{site: site} do
      taken = hd(Provision.page_paths())

      mine = create_page!(site_id: site.id, path: taken, template: ~S(<div>mine</div>))
      :ok = Ash.destroy!(mine, action: :master_destroy, authorize?: false, tenant: site.id)

      report = Provision.ensure!(site)

      refute taken in report.pages
      refute page(site, taken)
    end
  end

  # THE OTHER IDENTITY A PAGE ROW HAS, and the one no reading of paths can see. Left as a skip, it
  # was the one that mattered: `MishkaCmsCore.Dev.Seeds` writes a page called "Blog" at `/blog` on
  # every seeded site, so on every seeded site the blog's INDEX — the one page carrying
  # `blog-featured-posts` — was the single page never written, at an address nothing had taken, and
  # no later run was ever going to write it. A held name is now answered with the next free one.
  describe "a name that is not free" do
    test "is answered with another name, at the address the blog is read at", %{site: site} do
      with_an_editor()

      mine =
        create_page!(
          site_id: site.id,
          name: "Blog",
          path: "/weblog",
          template: ~S(<div>mine</div>)
        )

      report = Provision.ensure!(site)

      assert report.pages == Provision.page_paths(),
             "the definition whose name was taken was left out"

      assert report.snippets == [Provision.snippet_name()],
             "the run stopped before the snippet"

      assert report.skipped_pages == []

      index = page(site, hd(Provision.page_paths()))

      assert index, "the blog's index was not created"
      assert index.name == "blog-2"
      assert index.template =~ "blog-featured-posts"

      assert [renamed] = report.renamed_pages

      assert unmarked(PageProvision.note(renamed)) =~ ~s(its name "blog" is taken),
             "the admin is not told why their page is called something else"

      assert unmarked(PageProvision.note(renamed)) =~ ~s(so it was created as "blog-2")

      assert page(site, "/weblog").id == mine.id
      assert page(site, "/weblog").template == ~S(<div>mine</div>)
    end

    # THE NAME AS THE ROW CARRIES IT, which is not the name anybody typed: `master_create` slugifies
    # it, so "BLOG" and "Blog Post" are these definitions' names too and a comparison of the literals
    # would miss every one of them.
    test "counts one the site spelled its own way, and a second run still adds nothing", %{
      site: site
    } do
      create_page!(
        site_id: site.id,
        name: "BLOG",
        path: "/weblog",
        template: ~S(<div>mine</div>)
      )

      assert Provision.ensure!(site).pages == Provision.page_paths()

      assert %{components: [], pages: [], snippets: [], renamed_pages: []} =
               Provision.ensure!(site)
    end

    # AND A RERUN IS NOT A SECOND RENAME. The page is there at its own address now, so the PATH is
    # what holds it — a run that read only the name would find it taken all over again and write a
    # third copy of the blog's index at an address that already answers.
    test "does not write it again under yet another name on the next run", %{site: site} do
      create_page!(
        site_id: site.id,
        name: "Blog",
        path: "/weblog",
        template: ~S(<div>mine</div>)
      )

      Provision.ensure!(site)
      report = Provision.ensure!(site)

      assert report.pages == []
      assert report.renamed_pages == []
      assert Enum.map(report.skipped_pages, & &1.path) == Provision.page_paths()
      assert length(pages(site)) == length(Provision.page_paths()) + 1
    end
  end

  # REGISTERED HERE RATHER THAN RELIED ON FROM BOOT, the way `MishkaBlog.Test.HooksTest` does it:
  # `MishkaBlog.Application` starts its plugins while this suite's Mnesia registry is not up yet —
  # `test/test_helper.exs` starts that after the applications — so nothing this extension ships is
  # registered by the time a test runs. In production the registry is up first and boot does this.
  # `register/0` IS THE PLUGIN'S OWN, and it is an upsert keyed on the plugin name — so this is safe
  # whether or not the extension's supervisor already registered it at boot. `Event.write/1` is not:
  # it would leave two rows answering to one key, which is exactly what `Extensions.install/3`
  # refuses to pretend is one install. Only a started plugin is run, so it is started too.
  defp listening! do
    {:ok, _registered} = Installer.register()
    {:ok, _started} = Installer.start()
    :ok = EventHandler.do_compile(@event, :start, false)
    :ok
  end

  describe "some of the pages, at paths of the caller's" do
    @post "/:lang/blog/:slug"
    @kept "/:lang/:year/:monthnum/:slug"

    test "writes only the pages named, each at its own path, with the components", %{site: site} do
      report =
        Provision.ensure_pages!(site, %{@post => @kept, "/:lang/blog/tags" => "/:lang/blog/tags"})

      assert Enum.sort(report.pages) == Enum.sort([@kept, "/:lang/blog/tags"])
      assert %{extra: %{"record" => "blog:post"}, section: "blog"} = page(site, @kept)
      assert length(pages(site)) == 2
      assert length(components(site)) == length(Provision.component_names())
    end

    test "writes nothing again when asked again", %{site: site} do
      Provision.ensure_pages!(site, %{@post => @kept})
      again = Provision.ensure_pages!(site, %{@post => @kept})

      assert %{pages: [], components: []} = again
      assert [%{path: @kept}] = pages(site)
    end
  end

  describe "installing on request" do
    setup do
      listening!()
      with_an_editor()
    end

    # THE EVENT IS THE ONLY DOOR. Core never names this module; it fires the event and whichever
    # plugin answers to the key does the work — which is what makes a second extension nothing more
    # than a second plugin.
    test "gives the site everything when the installer names this extension", %{site: site} do
      assert {:ok, report} = Extensions.install(site.id, "mishka_blog")

      assert length(components(site)) == length(Provision.component_names())
      assert Enum.sort(Enum.map(pages(site), & &1.path)) == Enum.sort(Provision.page_paths())
      assert report.snippets == [Provision.snippet_name()]
      assert report.pages != []
    end

    # EVERY PLUGIN ON THE EVENT SEES EVERY CALL, so answering to somebody else's key would install
    # the blog when the operator asked for the shop.
    test "does nothing at all when the installer names another extension", %{site: site} do
      assert {:error, :no_plugin_answered} = Extensions.install(site.id, "mishka_shop")

      assert components(site) == []
      assert pages(site) == []
      refute_received {:snippet_offered, _offered}
    end

    # THE SITE REMEMBERS, IN THE SITE'S OWN SETTINGS. That is what sends an admin to the dashboard
    # instead of the installer on every visit after the first.
    test "records the version the site was set up at", %{site: site} do
      refute Extensions.installed?(site.id, :mishka_blog)

      assert Extensions.active?(site.id, :mishka_blog),
             "an extension is wanted until switched off"

      assert {:ok, _report} = Extensions.install(site.id, "mishka_blog")

      assert Extensions.installed?(site.id, :mishka_blog)
      assert Extensions.installed_version(site.id, :mishka_blog) == Provision.bundle_version()
    end

    # A SITE THAT WAS NOT SET UP MUST NOT LOOK AS IF IT WAS, or its menu opens a dashboard onto pages
    # that are not there and never offers to finish the job.
    test "records nothing when no plugin answered", %{site: site} do
      assert {:error, :no_plugin_answered} = Extensions.install(site.id, "mishka_shop")

      refute Extensions.installed?(site.id, "mishka_shop")
    end

    # ONLY THE RECORD SAYS SO. Core asks nothing of a site carrying no record of an install, so a site
    # holding the blog's pages without one reads as not installed, and asking writes nothing.
    test "a site holding the pages but no record of an install is not installed", %{site: site} do
      create_page!(site_id: site.id, path: hd(Provision.page_paths()), active: true)

      refute Extensions.installed?(site.id, :mishka_blog)
      assert Extensions.installed_version(site.id, :mishka_blog) == nil
      assert components(site) == []
    end

    # THE SCREEN GETS A FIXED MESSAGE, never the exception's own text; the log has the detail. An
    # admin of another site holds every name the install asks for, so the refusal is the
    # provision's own check of whose site it is, which raises after the plugin's permission gate.
    test "a failed install reports the fixed message and logs the exception", %{site: site} do
      elsewhere =
        create_site!(name: "elsewhere#{System.unique_integer([:positive])}", active: true)

      tenant = create_user_with_permissions!(["admin:dashboard:*"], site_id: elsewhere.id)

      log =
        capture_log(fn ->
          assert {:error, {:extension_failed, message}} =
                   Extensions.install(site.id, "mishka_blog", %{}, tenant)

          assert message ==
                   "The install did not finish. Press Install again; details are in the server log."

          refute message =~ "admin:dashboard"
        end)

      assert log =~ "[MishkaBlog] install on #{site.id} failed:"
      assert log =~ "a site admin may only provision their own site"
      refute Extensions.installed?(site.id, :mishka_blog)
      assert components(site) == []
    end

    test "is offered by the installer's own registry, with the label it declared" do
      assert entry = Enum.find(Extensions.offered(), &(&1.key == "mishka_blog"))

      assert entry.label == "Blog"
      assert entry.app == :mishka_blog
      assert entry.plugin == Installer
      assert entry.fields == []
    end

    # A SITE IS NEVER SET UP BEHIND SOMEBODY'S BACK. Creating one used to queue this work; it does
    # not any more, and a site added to a running CMS waits to be asked.
    test "is not what creating a site does" do
      name = "untouched#{System.unique_integer([:positive])}"
      site = create_site!(name: name, host: "#{name}.test", active: true)

      assert components(site) == []
      assert pages(site) == []
      refute_received {:snippet_offered, _offered}
    end
  end

  # WHO MAY ASK. A request with nobody behind it is the install wizard's own run, made before there
  # is a user, and it is answered only until the CMS is installed. After that it is refused like an
  # actor holding nothing, and nothing is written.
  describe "who may ask for an install" do
    setup do
      :persistent_term.erase(:mishka_installed)
      on_exit(fn -> :persistent_term.erase(:mishka_installed) end)

      listening!()
      with_an_editor()
    end

    test "a request with nobody behind it installs while the CMS is not installed yet", %{
      site: site
    } do
      refute Install.installed?()

      assert {:ok, report} = Extensions.install(site.id, "mishka_blog")

      assert report.pages != []
      assert length(components(site)) == length(Provision.component_names())
      assert Extensions.installed?(site.id, :mishka_blog)
    end

    test "a request with nobody behind it is refused once the CMS is installed, and writes nothing",
         %{site: site} do
      Install.mark_installed!()
      names = Enum.map(Provision.manifest().permissions, &elem(&1, 0))

      assert {:error, {:extension_failed, message}} = Extensions.install(site.id, "mishka_blog")

      for name <- ExtensionProvision.required(Provision.manifest()) do
        assert message =~ name
      end

      refute Extensions.installed?(site.id, :mishka_blog)
      assert components(site) == []
      assert pages(site) == []
      refute_received {:snippet_offered, _offered}
      assert stored_permissions(names) == []
    end

    for {who, master?} <- [{"a master", true}, {"a site admin", false}] do
      @master? master?

      test "#{who} holding every name installs once the CMS is installed", %{site: site} do
        Install.mark_installed!()

        admin =
          create_user_with_permissions!(["*"], site_id: if(@master?, do: nil, else: site.id))

        assert {:ok, report} = Extensions.install(site.id, "mishka_blog", %{}, admin)

        assert report.pages != []
        assert length(components(site)) == length(Provision.component_names())
        assert Extensions.installed?(site.id, :mishka_blog)
      end
    end

    for installed? <- [false, true] do
      @installed? installed?

      test "an actor holding none of what it writes is refused and nothing is written, #{if installed?, do: "after", else: "before"} the CMS is installed",
           %{site: site} do
        if @installed?, do: Install.mark_installed!()
        weak = create_user_with_permissions!(["admin:dashboard:blog:post"], site_id: site.id)

        assert {:error, {:extension_failed, message}} =
                 Extensions.install(site.id, "mishka_blog", %{}, weak)

        assert message =~ "needs these permissions"
        assert message =~ "admin:dashboard:runtime:component"
        refute Extensions.installed?(site.id, :mishka_blog)
        assert components(site) == []
        assert pages(site) == []
      end
    end

    test "the install wizard sets the blog up with nobody behind the request, and the same request is refused after it",
         %{site: site} do
      # THE WIZARD'S CHECKLIST OFFERS THE BLOG THROUGH ITS `installer:seed` PLUGIN, whose "pages"
      # part asks for this install.
      {:ok, _registered} = Seed.register()
      {:ok, _started} = Seed.start()
      :ok = EventHandler.do_compile(Seed.config(:__event__), :start, false)
      on_exit(fn -> Event.unregister(:name, Seed, false) end)

      assert {:ok, %{site: first}} =
               Bootstrap.run(%{
                 email: "owner-#{System.unique_integer([:positive])}@example.com",
                 password: "Password123!",
                 site_name: "Blog wizard",
                 host: "wizard-#{System.unique_integer([:positive])}.example.com",
                 parts: %{"mishka_blog" => ["pages"]}
               })

      # THE RUN COMPILES THE SITE ONTO DISK, as it does for a real one: its templates under
      # `priv/static/temp/runtime/<name>` and the media the starter content saves under
      # `uploads/<id>`. Neither goes away with the database's rollback, so each is removed here.
      on_exit(fn ->
        SiteState.delete(first.id)
        File.rm_rf(Helpers.static_temp_dir(["runtime", first.name]))
        File.rm_rf(Path.join([Media.static_dir(), "uploads", first.id]))
      end)

      assert Install.installed?()
      assert Extensions.installed?(first.id, :mishka_blog)
      # the site's own starter components (its header and footer) are there beside the blog's
      assert Provision.component_names() -- Enum.map(components(first), & &1.name) == []
      assert Provision.page_paths() -- Enum.map(pages(first), & &1.path) == []

      # AND THE BLOG'S PAGES HANG ON THE LAYOUT THE WIZARD WROTE FIRST, with its header and footer
      layout_id = SiteLayout.layout_id(first.id)
      assert <<_uuid::binary-size(36)>> = layout_id

      for path <- Provision.page_paths() do
        assert page(first, path).layout_id == layout_id, "#{path} is not on site-main"
      end

      assert {:error, {:extension_failed, _message}} = Extensions.install(site.id, "mishka_blog")

      refute Extensions.installed?(site.id, :mishka_blog)
      assert components(site) == []
    end
  end

  describe "the mark its pages carry" do
    test "says this extension gave the site the page, at the bundle's version", %{site: site} do
      MishkaBlog.Provision.ensure!(site.id)

      pages = provisioned_pages(site.id)

      assert pages != [], "the run wrote no pages to check"

      for page <- pages do
        assert MishkaCmsCore.Runtime.PageProvision.ours?(page, :mishka_blog),
               "#{page.path} carries no mark saying who gave it to the site"

        assert MishkaCmsCore.Runtime.PageProvision.provisioned_version(page) ==
                 MishkaBlog.Provision.bundle_version()
      end
    end
  end

  defp provisioned_pages(site_id) do
    paths = MishkaBlog.Provision.page_paths()

    MishkaCmsCore.Runtime.Page
    |> Ash.Query.for_read(:read_any, %{}, authorize?: false)
    |> Ash.Query.filter(site_id == ^site_id)
    |> Ash.read!(authorize?: false, page: [limit: 100])
    |> Map.fetch!(:results)
    |> Enum.filter(&(&1.path in paths))
  end

  defp stored_permissions(names) do
    MishkaCmsCore.Accounts.Permission
    |> Ash.Query.filter(name in ^names)
    |> Ash.read!(authorize?: false, page: false)
    |> Enum.map(& &1.name)
  end
end
