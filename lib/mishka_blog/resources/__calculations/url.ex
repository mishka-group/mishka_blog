# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Calculations.Url do
  @moduledoc """
  A post's full public address on its site, scheme, host and port included, as a reader or an
  agent opens it: the path of the site's post page filled from the post (`MishkaBlog.Address.of/3`)
  on the site's own host (`MishkaCmsCore.Helpers.site_url/2`).

  The page and the site are read from memory, so the calculation reads nothing. A post page whose
  path names `:category` also loads `first_category_slug`, in the statement that reads the posts;
  a read with no tenant, a master's, loads it whatever the path is.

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
  def calculate(posts, _opts, _context), do: Enum.map(posts, &url/1)

  defp category(site_id) when is_binary(site_id), do: Address.loads(BlogPost, site_id, nil)
  defp category(_any_site), do: [:first_category_slug]

  defp url(post) do
    with {:ok, %{host: host}} <- SiteState.get(post.site_id),
         "/" <> _ = path <- Address.of(post, post.site_id) do
      Helpers.site_url(host, path)
    else
      _no_address -> nil
    end
  end
end
