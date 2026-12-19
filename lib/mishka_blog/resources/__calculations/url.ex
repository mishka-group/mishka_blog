# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Calculations.Url do
  @moduledoc """
  A post's full public address on its site, scheme, host and port included, as a reader or an
  agent opens it: the path of the site's post page filled from the post (`MishkaBlog.Address.of/3`)
  on the site's own host (`MishkaCmsCore.Helpers.site_url/2`).

  The page and the site are read from memory. A post page whose path names `:category` also needs
  `first_category_slug`: a read of one site loads it in the statement that reads the posts, and a
  read with no tenant, a master's, loads it once per site its posts belong to, as the reader.
  Archived posts answer like any other.

  `nil` when the site has no post page or the post cannot fill its path, such as an unpublished
  post on a dated path.

      calculate :url, :string, MishkaBlog.Resources.Calculations.Url
  """
  use Ash.Resource.Calculation

  alias MishkaBlog.{Address, BlogPost}
  alias MishkaCmsCore.Helpers
  alias MishkaCmsCore.Runtime.States.SiteState

  @fields [:site_id, :slug, :language, :published_at, :number]

  @impl true
  def load(query, _opts, _context), do: @fields ++ category(query.tenant)

  @impl true
  def calculate(posts, _opts, %{tenant: site_id}) when is_binary(site_id),
    do: Enum.map(posts, &url/1)

  def calculate(posts, _opts, context) do
    urls =
      posts
      |> Enum.group_by(& &1.site_id)
      |> Enum.flat_map(fn {site_id, site_posts} ->
        site_posts |> with_category(site_id, context) |> Enum.map(&{&1.id, url(&1)})
      end)
      |> Map.new()

    Enum.map(posts, &Map.get(urls, &1.id))
  end

  defp category(site_id) when is_binary(site_id), do: Address.loads(BlogPost, site_id, nil)
  defp category(_any_site), do: []

  defp with_category(posts, site_id, context) do
    case Address.loads(BlogPost, site_id, nil) do
      [] ->
        posts

      loads ->
        Ash.load!(posts, loads,
          tenant: site_id,
          actor: context.actor,
          authorize?: context.authorize?
        )
    end
  end

  defp url(post) do
    with {:ok, %{host: host}} <- SiteState.get(post.site_id),
         "/" <> _ = path <- Address.of(post, post.site_id) do
      Helpers.site_url(host, path)
    else
      _no_address -> nil
    end
  end
end
