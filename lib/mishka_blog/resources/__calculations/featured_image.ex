# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Calculations.FeaturedImage do
  @moduledoc """
  A post's featured image as `MishkaCmsCore.Runtime.Media.Picture.picture/1` draws it:
  `%{relative_path:, dimensions:, placeholder:}`, with the size and placeholder of the site's
  Media row stored at that address, so the cover is written from its named variants with its
  `width`, `height` and `srcset`.

  A post with no featured image is `nil`. An address no Media row of the post's site holds (an
  external picture, a file since deleted) keeps its address with no dimensions, which the
  component draws as a plain `src`.

  The rows are read once for the whole batch, one query per site the posts belong to, on that
  site as its tenant and as the system: what a reader may see of a post is decided by the post's own read, and a Media row is
  never itself shown.

      calculate :featured_image, :map, MishkaBlog.Resources.Calculations.FeaturedImage
  """
  use Ash.Resource.Calculation

  require Ash.Query

  alias MishkaCmsCore.Runtime.Media

  @impl true
  def load(_query, _opts, _context), do: [:site_id, :featured_image_url]

  @impl true
  def calculate(records, _opts, _context) do
    found =
      records
      |> Enum.filter(&is_binary(&1.featured_image_url))
      |> Enum.group_by(& &1.site_id, & &1.featured_image_url)
      |> Enum.flat_map(&rows/1)
      |> Map.new(&{{&1.site_id, &1.relative_path}, &1})

    Enum.map(records, &picture(&1, found))
  end

  defp picture(%{featured_image_url: path, site_id: site_id}, found) when is_binary(path) do
    case Map.get(found, {site_id, path}) do
      %{dimensions: dimensions, placeholder: placeholder} ->
        %{relative_path: path, dimensions: dimensions, placeholder: placeholder}

      nil ->
        %{relative_path: path, dimensions: nil, placeholder: nil}
    end
  end

  defp picture(_post, _found), do: nil

  defp rows({site_id, paths}) when is_binary(site_id) do
    paths = Enum.uniq(paths)

    Media
    |> Ash.Query.for_read(:read, %{}, tenant: site_id, authorize?: false)
    |> Ash.Query.filter(relative_path in ^paths)
    |> Ash.Query.select([:site_id, :relative_path, :dimensions, :placeholder])
    |> Ash.read!(tenant: site_id, authorize?: false)
  end

  defp rows(_no_site), do: []
end
