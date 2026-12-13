# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Actions.Analytics do
  @moduledoc """
  One built-in panel of the blog analytics page, read as the action's actor: what
  `MishkaBlog.Dashboard.Analytics.load/5` answers for it, after the `blog:analytics:panel` plugins.

  ## Usage

      action :analytics, :term do
        argument :panel, :atom, allow_nil?: false
        argument :days, :integer, default: 30
        argument :filters, :map, default: %{}
        argument :compare, :boolean, default: false

        run MishkaBlog.Resources.Actions.Analytics
      end

  The period is the page's own (`MishkaBlog.Dashboard.Analytics.period/2`): `days` whole days
  ending today, narrowed by `filters` (a `category`, `tag`, `blogger` or `team` id, or a filter a
  plugin adds), with the window before it when `compare` is on.

  The site is the action's tenant: a site user's own, or the one a master runs it on. With no
  tenant, as the master twin runs, a master reads every site. The comment figures are read only for
  an actor who holds the comment area (`MishkaBlog.Dashboard.Overview.areas/1`); for any other they
  are `nil`, as on the page.
  """
  use Ash.Resource.Actions.Implementation

  alias MishkaBlog.Dashboard.{Analytics, Overview}

  @impl true
  def run(%{arguments: arguments}, _opts, %{actor: actor, tenant: tenant}) do
    filters = Map.drop(arguments.filters, ["days", "compare"])

    period =
      filters
      |> Map.merge(%{
        "days" => to_string(arguments.days),
        "compare" => to_string(arguments.compare)
      })
      |> Analytics.period(Map.keys(filters))
      |> Map.put(:site, tenant)

    data =
      Analytics.load(
        arguments.panel,
        {Analytics, :read, [arguments.panel]},
        actor,
        period,
        Overview.areas(actor).comment
      )

    {:ok, data}
  end
end
