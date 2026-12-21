# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Plugins.KnowledgeSources do
  @moduledoc """
  The blog's published posts as a linked source of Mishka Automation's Knowledge, on the
  `knowledge:sources` event: a site admin picks "Mishka Blog" as the way a memory keeps its
  pages, and a search of that memory finds the posts where they are, with no copy kept as a note.
  The source is declared as plain data, so the blog does not depend on Automation; when it is not
  installed the event has no listener and nothing happens.

  What a reader finds is what a visitor of the site's pages reads, by the blog's own rules:

    * the posts are indexed through `:public_list` read by the system, so a draft, a scheduled or
      an archived post is never indexed, and a post that leaves that read leaves search;
    * each candidate is read again through `:public_list` as the reader before it is answered, so
      `MishkaBlog.Resources.Preparations.OpenToActor` keeps out a post the reader may not open (its
      own lock, a locked category, a locked page) and another site's post;
    * `reach: {:locks, :permissions}` tags a post with its own lock, so a reader who may not open it
      is filtered out before ranking.

  A citation opens the post at its page on the site (`MishkaBlog.Address.of/3`, `url/2`).
  """
  use MishkaInstaller.Event.Hook, event: "knowledge:sources", initial: %{priority: 50}

  alias MishkaBlog.{Address, BlogPost}

  @impl true
  def call(%{maps: maps} = data) when is_list(maps),
    do: {:reply, %{data | maps: maps ++ [source()]}}

  def call(data), do: {:reply, data}

  @doc "The linked source the blog declares."
  @spec source() :: map()
  def source do
    %{
      key: "blog.posts",
      label: "Mishka Blog",
      summary: "The published posts of the blog, searched where they are.",
      mode: :linked,
      resource: BlogPost,
      read: :public_list,
      title: :title,
      text: [:subtitle, :excerpt, :content],
      format: :html,
      url: {__MODULE__, :url, []},
      reach: {:locks, :permissions}
    }
  end

  @doc """
  The path of `post` at the post page of `site_id`, its category read first when that path names
  one; `nil` when the site has no post page.
  """
  @spec url(struct(), String.t()) :: String.t() | nil
  def url(post, site_id) do
    post
    |> Ash.load!(Address.loads(BlogPost, site_id, Map.get(post, :language)),
      tenant: site_id,
      authorize?: false
    )
    |> Address.of(site_id)
  end
end
