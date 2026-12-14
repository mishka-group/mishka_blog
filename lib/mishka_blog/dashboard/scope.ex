# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Dashboard.Scope do
  @moduledoc """
  Every read of the blog dashboard — `MishkaBlog.Dashboard.Overview`,
  `MishkaBlog.Dashboard.Analytics` and the widgets under `MishkaBlog.Dashboard.Widgets` — as the
  user viewing it, through the resource's own policies.

  `query/4` starts the read of a resource for the viewer:

    * a master (a user whose `site_id` is nil) reads through the resource's master read —
      `:master_read` unless another is named — with no tenant, so it reads every site, or reads
      one site as its tenant through the primary `:read` when it names that site;
    * a site user reads through the resource's primary `:read` with its own site as the tenant, so
      it reads that site alone.

  Refine the query with filters, sorts, selects and loads, then run it with `count/1`, `sum/2`,
  `list/2` or, for a `GROUP BY`, `grouped/2`.
  The viewer is the query's actor, so the resource's policies decide what it reads: a viewer who
  does not hold the area a resource belongs to is refused, or has every row filtered out. They run
  without raising and give a refused or failed read as no data — `0` from `count/1` and `sum/2`,
  `[]` from `list/2` and `grouped/2`.

      MishkaBlog.BlogPost
      |> Scope.query(user)
      |> Ash.Query.filter(status == :draft)
      |> Scope.count()

  A resource with no master read of its own, such as `MishkaBlog.TeamMember`, names `:read`, which
  its policies keep to the viewer's site:

      Scope.query(MishkaBlog.TeamMember, user, :read)

  The viewer is required: `MishkaCmsCore.Dashboard.Widget.scope/1` tells a master from a site user
  and raises on a missing user, which is never read as a master.
  """
  require Ash.Query
  require Logger

  alias MishkaCmsCore.Dashboard.Widget

  @doc """
  The read action and the options to read with as `user`: `{master_action, [actor: user]}` for a
  master, `{:read, [actor: user, tenant: site_id]}` for a user of the site `site_id`.

  A master who names a `site` reads that site alone, `{:read, [actor: user, tenant: site]}`. A
  site user always reads its own site, whatever `site` names.
  """
  @spec read_for(map(), atom(), String.t() | nil) :: {atom(), keyword()}
  def read_for(user, master_action \\ :master_read, site \\ nil) do
    case {Widget.scope(user), site} do
      {nil, nil} -> {master_action, [actor: user]}
      {nil, site} -> {:read, [actor: user, tenant: site]}
      {site_id, _site} -> {:read, [actor: user, tenant: site_id]}
    end
  end

  @doc """
  A query of `resource` read as `user` — the action and options of `read_for/3`.

  The site a master names is also a filter on `site_id`: `grouped/2` hands the query to the data
  layer, which keeps a site user to its site through the policies' filter, and a master's query
  carries none.
  """
  @spec query(Ash.Resource.t(), map(), atom(), String.t() | nil) :: Ash.Query.t()
  def query(resource, user, master_action \\ :master_read, site \\ nil) do
    {action, opts} = read_for(user, master_action, site)

    resource
    |> Ash.Query.for_read(action, %{}, opts)
    |> named_site(Widget.scope(user), site)
  end

  defp named_site(query, nil, site) when is_binary(site),
    do: Ash.Query.filter(query, site_id == ^site)

  defp named_site(query, _scope, _site), do: query

  @doc """
  How many records `query` reads, or `0` when the read is refused or fails.
  """
  @spec count(Ash.Query.t()) :: non_neg_integer()
  def count(query) do
    case Ash.count(query) do
      {:ok, count} -> count
      {:error, error} -> no_data(query, error, 0)
    end
  end

  @doc """
  The sum of `field` over the records `query` reads, or `0` when there are none or the read is
  refused or fails.
  """
  @spec sum(Ash.Query.t(), atom()) :: non_neg_integer()
  def sum(query, field) do
    case Ash.sum(query, field, default: 0) do
      {:ok, sum} -> sum
      {:error, error} -> no_data(query, error, 0)
    end
  end

  @doc """
  The records `query` reads: the first `limit` of them, or every one for `:all`. `[]` when the read
  is refused or fails.

  `:all` needs an action whose pagination is optional: a site user's `:read`, or a master read that
  sets `required?: false`, such as `MishkaBlog.BlogPost`'s `:read_any`.
  """
  @spec list(Ash.Query.t(), pos_integer() | :all) :: [struct()]
  def list(query, limit \\ :all)

  def list(query, :all) do
    case Ash.read(query, page: false) do
      {:ok, records} -> records
      {:error, error} -> no_data(query, error, [])
    end
  end

  def list(query, limit) when is_integer(limit) and limit > 0 do
    case Ash.read(query, page: [limit: limit]) do
      {:ok, %{results: records}} -> records
      {:error, error} -> no_data(query, error, [])
    end
  end

  @doc """
  The rows of a `GROUP BY` over the records `query` reads, which an Ash read does not do. `[]`
  when the read is refused or fails.

  The query is authorized first, so the resource's policy filters and the tenant are in it, then
  handed to the data layer as an `Ecto.Query` with no select; `build` adds the joins, the
  `group_by` and the `select`. A join is by key to a row of the same site, as the rows the
  authorized query reads are.

      MishkaBlog.PostViewDaily
      |> Scope.query(user)
      |> Scope.grouped(&Ecto.Query.from(r in &1, group_by: r.day, select: {r.day, sum(r.views)}))
  """
  @spec grouped(Ash.Query.t(), (Ecto.Query.t() -> Ecto.Query.t())) :: [term()]
  def grouped(query, build) do
    with {:ok, true, authorized} <-
           Ash.can(query, query.context.private.actor,
             alter_source?: true,
             maybe_is: false,
             run_queries?: false
           ),
         {:ok, ecto} <- Ash.Query.data_layer_query(authorized) do
      ecto
      |> Ecto.Query.exclude(:select)
      |> Ecto.Query.exclude(:order_by)
      |> build.()
      |> AshPostgres.DataLayer.Info.repo(query.resource, :read).all()
    else
      {:ok, false} -> []
      {:error, error} -> no_data(query, error, [])
    end
  end

  defp no_data(_query, %Ash.Error.Forbidden{}, empty), do: empty

  defp no_data(query, error, empty) do
    Logger.warning(
      "blog dashboard read of #{inspect(query.resource)}.#{query.action.name} failed: " <>
        Exception.message(error)
    )

    empty
  end
end
