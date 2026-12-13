# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.TagGuardedStructTest do
  @moduledoc """
  GuardedStruct.AshResource coverage for `MishkaBlog.Tag`.
  """

  use MishkaBlog.DataCase, async: false
  @moduletag :unit

  if Code.ensure_loaded?(MishkaBlog) do
    alias MishkaBlog.Tag

    describe "guardedstruct wiring" do
      test "GS covers every Ash attribute" do
        assert MapSet.new([
                 :name,
                 :slug,
                 :description,
                 :seo_tags,
                 :permissions,
                 :language,
                 :language_group_id
               ]) == Tag.__guarded_field_name_set__()
      end
    end

    describe "direct __guarded_change__/1" do
      test "name + slug trim; language trim" do
        assert {:ok,
                %{
                  name: "Phoenix",
                  slug: "phoenix",
                  language: "en"
                }} =
                 Tag.__guarded_change__(%{
                   name: "  Phoenix  ",
                   slug: "  phoenix  ",
                   language: "  en  "
                 })
      end

      test "language over max_len=10 → max_len fires" do
        assert {:error, errs} = Tag.__guarded_change__(%{language: "english-language"})

        assert Enum.any?(errs, &match?(%{field: :language, action: :max_len}, &1))
      end

      test "language: BCP-47 shapes accepted as written, the action writes the canonical tag" do
        for {input, expected} <- [
              {"en", "en"},
              {"AR", "AR"},
              {"  en-US  ", "en-US"},
              {"zh-Hant", "zh-Hant"},
              {"pt-br", "pt-br"}
            ] do
          assert {:ok, %{language: ^expected}} = Tag.__guarded_change__(%{language: input})
        end
      end

      test "seo_tags: a list accepted, a non-list rejected" do
        assert {:ok, %{seo_tags: [%{tag: "meta", attrs: %{name: "robots"}, content: "noindex"}]}} =
                 Tag.__guarded_change__(%{
                   seo_tags: [%{tag: "meta", attrs: %{name: "robots"}, content: "noindex"}]
                 })

        assert {:error,
                [
                  %{
                    field: :seo_tags,
                    action: :list,
                    message: _
                  }
                ]} = Tag.__guarded_change__(%{seo_tags: "not a list"})
      end

      test "permissions: trim + downcase + reject empties + uniq" do
        assert {:ok, %{permissions: ["members:read", "members:write"]}} =
                 Tag.__guarded_change__(%{
                   permissions: ["  MEMBERS:READ  ", "Members:Read", "", "MEMBERS:WRITE"]
                 })
      end

      test "permissions: non-list is rejected" do
        assert {:error,
                [
                  %{
                    field: :permissions,
                    action: :list,
                    message: _
                  }
                ]} = Tag.__guarded_change__(%{permissions: "not a list"})
      end
    end
  end
end
