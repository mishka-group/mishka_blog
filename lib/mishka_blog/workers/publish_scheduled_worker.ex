# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Workers.PublishScheduledWorker do
  @moduledoc """
  Publishes every scheduled post whose time has come (Oban Cron): one `:master_publish` for each of
  `:due_scheduled` across all sites, run as the system (`authorize?: false`), read as a stream so a
  large backlog publishes in constant memory. Each post gets its scheduled time as `published_at` and
  loses its schedule (`MishkaBlog.Resources.Changes.PublishLifecycle`), and the publish notifies as
  any master publish does: the broadcast, the sitemap, the share card and the feeds follow.

  A post already published is no longer `:scheduled`, so a second run publishes nothing.

  A post that may not be published, because a plugin on `"blog:post:before_publish"` refused it or it
  no longer passes the blog's own checks, goes back to a draft with its schedule cleared
  (`:master_unpublish`), and the site's blog admins get one notification with the reason
  (`MishkaBlog.Notifiers.PostHeldBack`). It is not tried again: a person changes it and schedules or
  publishes it. The other posts of the run go on. Any other error (the database is away) fails the
  job, which Oban tries again.

  The host runs it on its crontab, once a minute:

      config :my_app, Oban,
        plugins: [
          {Oban.Plugins.Cron,
           crontab: [{"* * * * *", MishkaBlog.Workers.PublishScheduledWorker}]}
        ]
  """

  use Oban.Worker, queue: :maintenance, max_attempts: 3

  alias MishkaBlog.BlogPost
  alias MishkaBlog.Notifiers.PostHeldBack

  @impl Oban.Worker
  def perform(_job) do
    BlogPost
    |> Ash.Query.for_read(:due_scheduled, %{}, authorize?: false)
    |> Ash.stream!()
    |> Enum.flat_map(&publish/1)
    |> case do
      [] -> :ok
      errors -> {:error, errors}
    end
  end

  defp publish(post) do
    case write(post, :master_publish) do
      {:ok, _post} -> []
      {:error, %Ash.Error.Invalid{} = refused} -> hold_back(post, refused)
      {:error, error} -> [error]
    end
  end

  defp hold_back(post, refused) do
    case write(post, :master_unpublish) do
      {:ok, draft} ->
        :ok = PostHeldBack.tell(draft, refused)
        []

      {:error, error} ->
        [error]
    end
  end

  defp write(post, action),
    do: post |> Ash.Changeset.for_update(action, %{}, authorize?: false) |> Ash.update()
end
