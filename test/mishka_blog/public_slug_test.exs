# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.PublicSlugTest do
  @moduledoc """
  Public slugs are made by `MishkaSlug.Change` with the options of
  `MishkaCmsCore.Runtime.Languages.public_slug/1`: they keep the scripts of the site's languages.
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaCmsCore.Settings

  defp site_in(languages) do
    site = create_site!()
    {:ok, _} = Settings.put("site.languages", languages, site_id: site.id)
    site
  end

  defp tag_slug(site, slug, language \\ "en") do
    MishkaBlog.Tag
    |> Ash.Changeset.for_create(:create, %{name: "T", slug: slug, language: language},
      tenant: site.id,
      authorize?: false
    )
    |> Ash.create()
  end

  test "an Arabic title on a site with ar and en keeps Arabic" do
    site = site_in(["ar", "en"])
    assert {:ok, tag} = tag_slug(site, "تسعير البرمجيات", "ar")
    assert tag.slug == "تسعير-البرمجيات"
  end

  test "an Arabic title on an English-only site is refused on slug" do
    site = site_in(["en"])
    assert {:error, error} = tag_slug(site, "تسعير")
    assert [%{field: :slug}] = error.errors
    assert Exception.message(error) =~ "slug"
  end

  # Urdu writes kaf and yeh as U+06A9 and U+06CC, so Arabic U+0643 and U+064A are folded into them.
  test "Arabic yeh and kaf fold to the Urdu letters for the language ur" do
    site = site_in(["ur", "en"])
    assert {:ok, tag} = tag_slug(site, "كتاب علي", "ur")
    assert tag.slug == "\u06A9\u062A\u0627\u0628-\u0639\u0644\u06CC"
  end

  test "English with accents becomes ASCII and an underscore stays" do
    site = site_in(["en"])
    assert {:ok, tag} = tag_slug(site, "Café Crème snake_case", "en")
    assert tag.slug == "cafe-creme-snake_case"
  end

  test "the options are the ones a form preview reads off the action" do
    site = site_in(["ur", "en"])

    changeset =
      Ash.Changeset.for_create(MishkaBlog.Tag, :create, %{language: "ur"},
        tenant: site.id,
        authorize?: false
      )

    options =
      MishkaSlug.Change.slug_options(
        MishkaCmsCore.Runtime.Languages.public_slug(language: :language),
        changeset
      )

    assert {:ok, "كتاب"} != MishkaSlug.slugify("كتاب", options)
    assert {:ok, "\u06A9\u062A\u0627\u0628"} = MishkaSlug.slugify("كتاب", options)
  end
end
