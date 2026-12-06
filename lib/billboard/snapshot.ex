defmodule Billboard.Snapshot do
  @moduledoc """
  What each builder page shows visitors, read in one go: its live
  version, with its sections and their children, once it has been
  committed (`pages`), and its starter until then (`starters`), and the
  pages the admin made in the editor (`made`, `Billboard.Directory`), and,
  on a site that keeps them, the old addresses that forward to new ones
  (`redirects`, `Billboard.Redirects`), less any a page now holds.
  `Billboard.Cache` holds one.

  Starters are built here, once per snapshot, rather than on every
  render: they may read the site's own data, so a change to that data
  should refresh the cache too (`Billboard.CacheNotifier`). A starter
  whose data can't be read is left out, rather than kept with its
  defaults, and `Billboard.Pages.page_for/1` builds it on each render
  until the next snapshot.

  A live section of a component the site no longer has
  (`Billboard.Content.Retired`) stays in its version, which the editor
  reads, and visitors' pages draw nothing for it. Each build logs a
  warning for each one, naming its key and its page, so it's said once
  each time the cache is filled, at start-up and after each publish,
  rather than on every visit.
  """
  require Logger

  alias Billboard.Directory

  defstruct pages: %{}, starters: %{}, made: [], redirects: %{}

  @type pattern :: String.t() | nil

  @type t :: %__MODULE__{
          pages: %{pattern() => struct()},
          starters: %{pattern() => struct()},
          made: [Billboard.Directory.Page.t()],
          redirects: %{String.t() => String.t()}
        }

  @doc """
  Reads the live versions from the database, and builds the starter of
  every page that has none.
  """
  def build do
    live =
      Map.new(
        Billboard.Site.domain!().list_live_versions!(authorize?: false),
        &{&1.page.pattern, &1}
      )

    Enum.each(live, fn {pattern, version} -> warn_retired(pattern, version) end)
    made = made()
    pages = Directory.with_made(Billboard.Site.pages(), made)

    %__MODULE__{
      pages: live,
      made: made,
      redirects: redirects(pages),
      starters:
        for(
          %{pattern: pattern} <- pages,
          not Map.has_key?(live, pattern),
          {:ok, starter} <- [starter(pattern)],
          into: %{},
          do: {pattern, starter}
        )
    }
  end

  # The pages the admin made, on a site that makes them.
  defp made do
    case Billboard.Site.new_pages() do
      nil ->
        []

      kind ->
        Billboard.Site.resource!(:page)
        |> Ash.Query.for_read(:made)
        |> Ash.read!(authorize?: false)
        |> Enum.map(
          &%Directory.Page{pattern: &1.pattern, label: &1.label, kind: kind, made: true}
        )
    end
  end

  # The redirects, on a site that keeps them, less those from an address
  # a page holds now, which is that page's.
  defp redirects(pages) do
    case Billboard.Site.redirect_resource() do
      nil ->
        %{}

      resource ->
        held = MapSet.new(pages, & &1.pattern)

        for %{from: from, to: to} <- Ash.read!(resource, authorize?: false),
            not MapSet.member?(held, from),
            into: %{},
            do: {from, to}
    end
  end

  defp warn_retired(pattern, version) do
    for section <- Enum.flat_map(version.sections, &[&1 | &1.children]),
        Billboard.Content.Retired.retired?(section) do
      Logger.warning(
        "The live #{page_name(pattern)} holds a section of “#{section.content.value.component}”, " <>
          "a component the site no longer has, so visitors don't see it (section " <>
          "#{inspect(section.key)}). Remove it in the page editor, or migrate it with " <>
          "Billboard.Pages.migrate_sections/3."
      )
    end
  end

  defp page_name(nil), do: "shared library"
  defp page_name(pattern), do: "page #{pattern}"

  # Strict, so a failed read never leaves defaults in the cache. One
  # page's failure costs only that page its place.
  defp starter(pattern) do
    {:ok, Billboard.Site.starter!(pattern)}
  rescue
    error ->
      Logger.error(
        "Starter for #{inspect(pattern)} left out of the pages cache: " <>
          Exception.message(error)
      )

      :error
  end

  @doc """
  What the builder page at route `pattern` (`nil` for the shared-sections
  library) shows visitors: its live version, else its starter, or `nil`
  for a page the builder doesn't know.
  """
  @spec page(t(), pattern()) :: struct() | nil
  def page(%__MODULE__{pages: pages, starters: starters}, pattern),
    do: Map.get(pages, pattern) || Map.get(starters, pattern)

  @doc "Whether the page at route `pattern` has a live version: whether it's been published."
  @spec published?(t(), pattern()) :: boolean()
  def published?(%__MODULE__{pages: pages}, pattern), do: Map.has_key?(pages, pattern)
end
