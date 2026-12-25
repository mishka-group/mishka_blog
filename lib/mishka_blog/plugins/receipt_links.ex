# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Plugins.ReceiptLinks do
  @moduledoc """
  "Open the record" of an agent receipt about a post, on Mishka Automation's
  `automation:receipt:links` event: the posts page with that post open in its form
  (`MishkaBlogWeb.Live.Admin.Dashboard.Post.Index`). The blog does not depend on Automation; when it
  is not installed the event is never asked and nothing happens.

  Automation decides who sees the link: a person who may open the posts page and read the post. A
  category, a tag, a blogger, a team and a comment keep the link Automation gives them, their list.
  """
  use MishkaInstaller.Event.Hook, event: "automation:receipt:links", initial: %{priority: 50}

  use Gettext, backend: MishkaCmsCore.Gettext

  @impl true
  def call(%{resource: "MishkaBlog.BlogPost", subject_id: id, link: nil} = data)
      when is_binary(id) and id != "" do
    path = "/admin/dashboard/blog/posts?" <> URI.encode_query(%{"post" => id})
    {:reply, %{data | link: %{label: gettext("Open the post"), path: path}}}
  end

  def call(data), do: {:reply, data}
end
