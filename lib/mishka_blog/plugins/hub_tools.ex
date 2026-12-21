# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Plugins.HubTools do
  @moduledoc """
  The blog's public reads an agent may call with no sign-in, on the `hub:tools` event of the CMS
  hub: the published posts and one post by its slug, the active categories and one category, and
  the tags and one tag. Each is declared as plain data, so the blog does not depend on the hub;
  when no hub is installed the event has no listener and nothing happens.

      %{
        name: "blog:blog_post:public_list",
        resource: MishkaBlog.BlogPost,
        action: :public_list,
        open_to: :anyone,
        open_fields: [:title, :slug, :excerpt],
        open_args: [:language]
      }

  A declaration opens nothing by itself. A master opens a site, a site admin puts the tool into
  an MCP open to anyone, and then the read runs with no actor, as a visitor's does: the action's
  own filter and `MishkaBlog.Resources.Preparations.OpenToActor` keep it to what a visitor of the
  site's pages may read, so a draft, a scheduled or an archived post, a locked record and another
  site's row are never in the answer.

    * `open_fields` is an allow list: the answer holds only these and the record's id. A post's
      `permissions`, `status`, `schema` and the like are left out; its `url` is the whole address
      a reader opens it at (`MishkaBlog.Resources.Calculations.Url`).
    * `open_args` are the action's own arguments a stranger may send; a list takes an optional
      `language` (a language tag such as `de`; every language when left out), a read of one
      record takes none, so a stranger sends its `slug`. Both lists also take `limit` and
      `offset`.

  `tools/0` is what it declares; `MishkaBlog.Plugins.HubToolsTest` checks each one against its
  resource, the way the hub does before it offers a tool.
  """
  use MishkaInstaller.Event.Hook, event: "hub:tools", initial: %{priority: 50}

  alias MishkaBlog.{BlogPost, Collection, Tag}

  @post_fields [
    :title,
    :subtitle,
    :slug,
    :excerpt,
    :content,
    :featured_image_url,
    :reading_time_minutes,
    :published_at,
    :language,
    :url
  ]
  @term_fields [:name, :slug, :description, :language]

  @impl true
  def call(%{tools: tools} = data) when is_list(tools),
    do: {:reply, %{data | tools: tools ++ tools()}}

  def call(data), do: {:reply, data}

  @doc "The blog's reads open to anyone, as the hub's `hub:tools` event takes them."
  @spec tools() :: [map()]
  def tools do
    [
      tool("blog:blog_post:public_list", BlogPost, :public_list, @post_fields, [],
        open_args: [:language],
        summary: "The site's published posts, newest first, 20 at a time"
      ),
      tool("blog:blog_post:public_get", BlogPost, :public_get, @post_fields, [:slug],
        summary: "One published post, by its slug"
      ),
      tool("blog:collection:public_list", Collection, :public_list, @term_fields, [],
        open_args: [:language],
        summary: "The site's categories"
      ),
      tool("blog:collection:public_get", Collection, :public_get, @term_fields, [:slug],
        summary: "One category, by its slug"
      ),
      tool("blog:tag:public_list", Tag, :public_list, @term_fields, [],
        open_args: [:language],
        summary: "The site's tags"
      ),
      tool("blog:tag:public_get", Tag, :public_get, @term_fields, [:slug],
        summary: "One tag, by its slug"
      )
    ]
  end

  defp tool(name, resource, action, fields, get_by, opts) do
    %{
      name: name,
      resource: resource,
      action: action,
      group: "content",
      default: :alone,
      open_to: :anyone,
      open_fields: fields,
      open_args: Keyword.get(opts, :open_args, []),
      get_by: get_by,
      summary: Keyword.fetch!(opts, :summary)
    }
  end
end
