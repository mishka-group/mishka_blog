# SPDX-FileCopyrightText: 2026 Mishka Group contributors <https://github.com/mishka-group/mishka_blog/graphs/contributors>
#
# SPDX-License-Identifier: Apache-2.0

defmodule MishkaBlog.AgentRules do
  @moduledoc """
  The rules of `MishkaBlog.Plugins.AgentActions` as the core Mishka Blog is compiled with can read them.

  A rule may name what the record is (`on:`) beside what the call sets (`when:`). A core that does not read
  `on:` yet refuses the whole declaration, so there each rule is given without it. It then asks at least as
  often: a rule that only named the record holds for every record, and `when:` is read for the record too.

  | The rule | With such a core |
  |---|---|
  | `{:ask, on: [status: ["approved"]]}` | `:ask` |
  | `{:ask, when: [status: ["spam"]], on: [status: ["approved"]]}` | `{:ask, when: [status: ["spam"]]}` |
  """

  alias MishkaCmsCore.Agent.Actions

  @doc "`rules` as they are, or without their `on:` when the core does not read it."
  @spec readable([tuple()]) :: [tuple()]
  def readable(rules), do: readable(rules, on_the_record?())

  @doc "`readable/1`, told by `on?` whether the core reads `on:`."
  @spec readable([tuple()], boolean()) :: [tuple()]
  def readable(rules, true), do: rules
  def readable(rules, false), do: Enum.map(rules, &without_on/1)

  @doc "Whether the core reads what a rule says of the record."
  @spec on_the_record?() :: boolean()
  def on_the_record? do
    :rules
    |> Actions.checked([{MishkaBlog.BlogPost, :update, {:ask, on: [status: ["published"]]}}])
    |> elem(0) == :ok
  end

  defp without_on({resource, action, {rule, conditions}}) do
    case Keyword.delete(conditions, :on) do
      [] -> {resource, action, rule}
      called -> {resource, action, {rule, called}}
    end
  end

  defp without_on(rule), do: rule
end
