# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.Resources.Changes.GuestEmail do
  @moduledoc """
  Stores a guest's email with its domain in ACE form (`MishkaCmsCore.Accounts.Types.Email.normalize/1`),
  so `ada@bücher.de` and `ada@xn--bcher-kva.de` are one address for a moderator reading the comment.

  The conversion runs in a `before_action`, after the guarded_struct change has trimmed, lowered
  and stripped the markup from the address, and before `MishkaCmsCore.Accounts.Validations.ValidEmail`,
  which refuses an address the conversion could not convert (`ada@xn--zz.com`, `müller@bücher.de`)
  with a sentence. An address with no byte over 127 is left as it is.

  The column stays a `:string`, so a host needs no migration: the core's `Email` type would turn
  it into a `citext` and a `%Ash.CiString{}`, which guarded_struct's `string` check refuses.

      create :create do
        change MishkaBlog.Resources.Changes.GuestEmail
        validate {MishkaCmsCore.Accounts.Validations.ValidEmail, field: :guest_email},
          before_action?: true
      end
  """
  use Ash.Resource.Change

  alias MishkaCmsCore.Accounts.Types.Email

  @impl Ash.Resource.Change
  def change(changeset, _opts, _context),
    do: Ash.Changeset.before_action(changeset, &converted/1)

  defp converted(changeset) do
    case Ash.Changeset.fetch_change(changeset, :guest_email) do
      {:ok, email} when is_binary(email) ->
        Ash.Changeset.force_change_attribute(changeset, :guest_email, Email.normalize(email))

      _unchanged_or_empty ->
        changeset
    end
  end
end
