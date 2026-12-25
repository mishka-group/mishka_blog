# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Notifiers.PostHeldBack do
  @moduledoc """
  Tells a site's blog admins and the masters that a scheduled post was not published at its time and
  is a draft again, with the reason (`MishkaBlog.Workers.PublishScheduledWorker`). Nobody was there
  to read it on a form. One notification for each post held back, to the audience of
  `MishkaBlog.Notifiers.PostPublished`; its switch is registered by
  `MishkaBlog.Notifiers.NotifySettings`.
  """

  use Gettext, backend: MishkaCmsCore.Gettext

  alias MishkaCmsCore.Notify
  alias MishkaGervaz.Errors

  @type_name "blog:post:held_back"
  @audience ["admin:dashboard:blog:post"]
  @longest 500

  @doc "The notification's type, by which a person and a site switch it off."
  @spec type() :: String.t()
  def type, do: @type_name

  @doc "Tells that `post` was held back for `error`, what the write that would publish it answered."
  @spec tell(MishkaBlog.BlogPost.t(), Ash.Error.Invalid.t()) :: :ok
  def tell(post, error) do
    title = to_string(post.title)
    reason = reason(error)

    Notify.deliver(
      %{
        type: @type_name,
        title: gettext_noop("A scheduled post was not published"),
        body: "#{title}: #{reason}",
        icon: "hero-exclamation-triangle",
        link: "/admin/dashboard/blog/posts?post=#{post.id}",
        source: "mishka_blog",
        metadata: %{"title" => title, "slug" => to_string(post.slug), "reason" => reason}
      },
      tenant_permissions: @audience,
      master_permissions: @audience,
      site_id: post.site_id
    )

    :ok
  end

  defp reason(error),
    do: error |> Errors.extract_error_message(MishkaBlog.BlogPost) |> String.slice(0, @longest)
end
