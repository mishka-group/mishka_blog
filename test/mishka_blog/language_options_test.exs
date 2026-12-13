# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.LanguageOptionsTest do
  @moduledoc """
  The languages a list's Language filter and a form's Language box offer: a site admin their own
  site's, in the site's order; a master who picked a site in the top bar that site's; a master on
  All sites every site's. Read from the sites' settings, never from other sites' rows.
  """
  use MishkaBlog.DataCase, async: false

  alias MishkaBlog.{BlogPost, Collection, Tag}
  alias MishkaCmsCore.Accounts.AdminSite
  alias MishkaCmsCore.Runtime.States.SettingsState
  alias MishkaCmsCore.Settings

  @resources [BlogPost, Collection, Tag]

  setup do
    site_a = create_site!()
    site_b = create_site!()

    {:ok, _} = Settings.put("site.languages", ["fr", "en"], site_id: site_a.id)
    {:ok, _} = Settings.put("site.languages", ["de", "en"], site_id: site_b.id)

    on_exit(fn ->
      SettingsState.delete(site_a.id, "site.languages")
      SettingsState.delete(site_b.id, "site.languages")
    end)

    create_blog_tag!(site_id: site_b.id, language: "de")

    %{
      site_a: site_a,
      site_b: site_b,
      master: create_user_with_permissions!(["*"]),
      admin_a: create_user_with_permissions!(["*"], site_id: site_a.id)
    }
  end

  defp filter_offers(resource, user) do
    state = MishkaGervaz.Table.Web.State.init("languages", resource, user)
    filter = Enum.find(state.static.filters, &(&1.name == :language))
    Enum.map(filter.options, &elem(&1, 1))
  end

  defp field_offers(resource, user, field_values \\ %{}) do
    state =
      "languages"
      |> MishkaGervaz.Form.Web.State.init(resource, user)
      |> MishkaGervaz.Form.Web.State.update(field_values: field_values)

    field = Enum.find(state.static.fields, &(&1.name == :language))
    Enum.map(field.options.(state), &elem(&1, 1))
  end

  for resource <- @resources do
    @resource resource

    test "#{inspect(resource)}: a site admin's filter and form offer their site's languages, in its order",
         ctx do
      assert filter_offers(@resource, ctx.admin_a) == ["fr", "en"]
      assert field_offers(@resource, ctx.admin_a) == ["fr", "en"]
    end

    test "#{inspect(resource)}: a master who picked a site is offered that site's languages",
         ctx do
      acting = AdminSite.acting(ctx.master, ctx.site_b.id)

      assert filter_offers(@resource, acting) == ["de", "en"]
      assert field_offers(@resource, acting) == ["de", "en"]
    end

    test "#{inspect(resource)}: a master on All sites is offered every site's languages, and the form's site's once it has one",
         ctx do
      across = filter_offers(@resource, ctx.master)
      assert Enum.all?(["fr", "de", "en"], &(&1 in across))

      assert Enum.all?(["fr", "de", "en"], &(&1 in field_offers(@resource, ctx.master)))
      assert field_offers(@resource, ctx.master, %{site_id: ctx.site_b.id}) == ["de", "en"]
    end
  end
end
