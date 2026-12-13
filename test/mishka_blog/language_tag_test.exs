# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.LanguageTagTest do
  @moduledoc """
  The language of a post, a collection and a tag is stored as its canonical tag, the core's one rule
  for every language field (`MishkaCmsCore.Runtime.Resources.Changes.CanonicalLanguage`): what is
  typed in any case is stored as CLDR writes it, and what is not a language is refused on the field.
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaBlog.{BlogPost, Collection, Tag}

  @kinds [
    {BlogPost, :create_blog_post!, %{title: "A post", content: "<p>Words.</p>"}},
    {Collection, :create_collection!, %{name: "A collection", status: :active}},
    {Tag, :create_blog_tag!, %{name: "a-tag"}}
  ]

  for {resource, factory, fields} <- @kinds do
    @resource resource
    @factory factory
    @fields fields

    describe "#{inspect(resource)}" do
      test "a site admin's create stores the canonical tag of what was typed" do
        site = create_site!()
        record = apply(MishkaBlog.Test.Factory, @factory, [[site_id: site.id, language: "PT-br"]])

        assert record.language == "pt-BR"
      end

      test "a master's create stores it too" do
        site = create_site!()

        params =
          Map.merge(@fields, %{
            slug: "a-#{System.unique_integer([:positive])}",
            language: "zh-hant",
            site_id: site.id
          })

        record =
          @resource
          |> Ash.Changeset.for_create(:master_create, params, authorize?: false)
          |> Ash.create!()

        assert record.language == "zh-Hant"
      end

      test "an update by a site admin or a master stores the canonical tag" do
        site = create_site!()
        record = apply(MishkaBlog.Test.Factory, @factory, [[site_id: site.id]])

        assert update!(record, :update, "ZH-HANT", tenant: site.id).language == "zh-Hant"
        assert update!(record, :master_update, "iw", []).language == "he"
        assert update!(record, :update, "fr_FR", tenant: site.id).language == "fr-FR"
      end

      test "what is not a language is refused on the field, for a site admin and a master" do
        site = create_site!()
        record = apply(MishkaBlog.Test.Factory, @factory, [[site_id: site.id]])

        for {action, opts} <- [update: [tenant: site.id], master_update: []],
            language <- ["xx", "English", "e", "123"] do
          assert {:error, %Ash.Error.Invalid{errors: errors}} =
                   record
                   |> Ash.Changeset.for_update(
                     action,
                     %{language: language},
                     [authorize?: false] ++ opts
                   )
                   |> Ash.update()

          assert Enum.any?(errors, &(&1.field == :language))
        end
      end
    end
  end

  defp update!(record, action, language, opts) do
    record
    |> Ash.Changeset.for_update(action, %{language: language}, [authorize?: false] ++ opts)
    |> Ash.update!()
  end
end
