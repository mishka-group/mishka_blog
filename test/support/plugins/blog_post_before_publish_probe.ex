# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Test.Plugins.BlogPostBeforePublishProbe do
  @moduledoc """
  Test plugin on `blog:post:before_publish`: tells the `:__blog_before_publish__` test process which
  post it was asked about and its `meta`, refuses one whose title holds "refused" and raises on one
  whose title holds "broken".
  """
  use MishkaInstaller.Event.Hook, event: "blog:post:before_publish"

  @impl true
  def call(changeset, meta) do
    title = to_string(Ash.Changeset.get_attribute(changeset, :title))

    if pid = Process.whereis(:__blog_before_publish__), do: send(pid, {:asked, title, meta})

    if title =~ "broken", do: raise("the probe is broken")

    case title =~ "refused" do
      true ->
        error = [field: :title, message: "This word may not be published."]
        {:reply, Ash.Changeset.add_error(changeset, error)}

      false ->
        {:reply, changeset}
    end
  end
end
