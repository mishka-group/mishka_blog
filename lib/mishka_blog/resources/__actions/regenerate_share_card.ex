# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Actions.RegenerateShareCard do
  @moduledoc """
  Draws a record's share card again, over the old picture: the Regenerate button of the record's
  Share image field, as an action a person or an agent runs.

  The generic action takes the record's id. The record is read as the caller, through `:master_get`
  and with no tenant when `:master` is set, so the resource's own policies decide who may. The card
  it shows is `MishkaBlog.ShareCards.target/1`, queued with `force: true`
  (`MishkaCmsCore.Runtime.ShareCard.refresh/3`) and drawn in the background; the answer says it was
  queued. A record a visitor cannot open (a post not published, a category or a team not active, an
  archived tag or blogger) shows no card and is refused with a sentence saying so. Nothing is saved.

  ## Usage

      action :regenerate_share_card, :map do
        argument :team_id, :uuid, allow_nil?: false

        run {MishkaBlog.Resources.Actions.RegenerateShareCard, record: :team_id}
      end

  ## Options

  * `:record` - Required. The argument that holds the record's id.
  * `:master` - Read the record through `:master_get` on every site. Defaults to `false`.
  """
  use Ash.Resource.Actions.Implementation
  use Gettext, backend: MishkaCmsCore.Gettext

  alias MishkaBlog.ShareCards
  alias MishkaCmsCore.Runtime.ShareCard

  @impl true
  def run(input, opts, context) do
    record_id = Map.fetch!(input.arguments, Keyword.fetch!(opts, :record))

    with {:ok, record} when not is_nil(record) <-
           Ash.get(input.resource, record_id, record_opts(context, opts[:master] == true)),
         {:record, _kind, _captures} = target <- ShareCards.target(record),
         :ok <- ShareCard.refresh(record.site_id, target, force: true) do
      {:ok, %{queued: true, card: target_name(target)}}
    else
      {:ok, nil} -> {:error, Ash.Error.Query.NotFound.exception(resource: input.resource)}
      nil -> {:error, no_card(Keyword.fetch!(opts, :record))}
      {:error, error} -> {:error, error}
    end
  end

  defp record_opts(context, true),
    do: Ash.Scope.to_opts(context, action: :master_get, tenant: nil)

  defp record_opts(context, false), do: Ash.Scope.to_opts(context)

  defp target_name({:record, kind, _captures}), do: kind

  defp no_card(field) do
    Ash.Error.Action.InvalidArgument.exception(
      field: field,
      message:
        dgettext(
          "errors",
          "This record shows no share card: only a published post, an active category or team, and a tag or blogger that is not archived have one."
        )
    )
  end
end
