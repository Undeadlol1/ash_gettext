defmodule AshGettext.Calculations.EnumLabel do
  @moduledoc """
  The translated label of an enum attribute, in the language of the query's
  actor. With no actor, Gettext's current locale.

  `AshGettext.Resource` adds this as `<attribute>_label`. A `nil` value stays
  `nil`; a list attribute gives a list of labels.
  """

  use Ash.Resource.Calculation

  @impl true
  def load(_query, opts, _context), do: [opts[:attribute]]

  @impl true
  def calculate(records, opts, context) do
    labels = fn ->
      Enum.map(records, &label(opts[:enum], Map.get(&1, opts[:attribute])))
    end

    case language(records, opts[:enum].__ash_gettext_enum__(), context) do
      {backend, locale} -> Gettext.with_locale(backend, locale, labels)
      nil -> labels.()
    end
  end

  defp language([], _backend, _context), do: nil

  defp language([%resource{} | _], backend, context) do
    case AshGettext.Info.resolved(Ash.Resource.Info.domain(resource), context.actor, backend) do
      {_backend, _locale} = language -> language
      _no_answer -> callers_language(backend, context)
    end
  end

  # Ash loads some related records in a task, which has no Gettext language of its own.
  defp callers_language(backend, %{
         source_context: %{shared: %{ash_gettext_caller: {caller, locale}}}
       })
       when caller != self() do
    if Gettext.get_locale(backend) == AshGettext.source_locale(backend), do: {backend, locale}
  end

  defp callers_language(_backend, _context), do: nil

  defp label(enum, values) when is_list(values), do: Enum.map(values, &label(enum, &1))
  defp label(_enum, nil), do: nil
  defp label(enum, value), do: enum.label(value)
end
