defmodule Billboard.Starter do
  @moduledoc """
  What a page shows before its first commit: its starter, an unsaved
  version of the site's version resource with `status: :starter` and its
  sections, each with its `children` loaded. A page with no live version
  renders its starter, and its first edit copies it into a draft, so the
  first commit changes nothing a visitor didn't change.

  A site names its starter module in `use Billboard.Site`, as
  `starter: MySite.Pages.Starter`:

      defmodule MySite.Pages.Starter do
        @behaviour Billboard.Starter

        alias MySite.Pages.{Section, Version}

        @impl true
        def version("/") do
          hero = Billboard.Component.build!(:hero, %{heading: "Welcome"})

          %Version{
            status: :starter,
            sections: [
              %Section{key: "hero", position: 0, children: [], content: %Ash.Union{type: :hero, value: hero}}
            ]
          }
        end

        def version(_pattern), do: %Version{status: :starter, sections: []}
      end

  A starter's keys are fixed strings, so its sections keep their
  identity from one build to the next, and a part with an id takes the
  same id on every build: the editor builds its form from one build and
  the first edit copies another.

  `version/1` never raises. If what it reads can't be read, it logs and
  uses defaults, so the page still renders. `version!/1`, which is
  optional, raises instead. `Billboard.Snapshot` caches starters through
  it, so a starter built from defaults that stand in for unread data
  never outlives the failure. Without it, the cache uses `version/1`.

  A site that names no starter starts every page as an empty version of
  its own version resource, which it names in `resources:`.

  A page the admin made in the editor (`new_pages:`) is asked of the
  starter like any other, by its address, such as `"/adhd-in-girls"`.
  When the starter gives it no sections, and the site has a `:hero`
  component, it opens with the hero's placeholder, whose words hold
  Publish back until they're typed over.
  """

  @doc "The starter of the page at `pattern`. Never raises."
  @callback version(Billboard.Site.pattern()) :: struct()

  @doc "Like `version/1`, but raises when what the starter reads can't be read."
  @callback version!(Billboard.Site.pattern()) :: struct()

  @optional_callbacks version!: 1

  # `use Billboard.Site` calls these with the site's `starter:` and the
  # site itself, whose version resource an empty starter is, whichever
  # site is configured.

  @doc false
  def version(nil, pattern, site), do: opened(empty(site), pattern, site)
  def version(starter, pattern, site), do: opened(starter.version(pattern), pattern, site)

  @doc false
  def version!(nil, pattern, site), do: opened(empty(site), pattern, site)

  def version!(starter, pattern, site) do
    version =
      if Code.ensure_loaded?(starter) and function_exported?(starter, :version!, 1),
        do: starter.version!(pattern),
        else: starter.version(pattern)

    opened(version, pattern, site)
  end

  # A page the admin made (any pattern the site's `pages` don't name,
  # on a site with `new_pages:`) opens with the site's hero, as the
  # rules want, when its starter gives it no sections: the hero's
  # placeholder, whose words are filler until they're typed over.
  defp opened(%{sections: []} = version, pattern, site) when is_binary(pattern) do
    if made?(pattern, site) and hero?(site) do
      hero = Billboard.Component.build!(:hero, Billboard.SiteOptions.placeholder(:hero))
      section = site.resources()[:section]

      %{
        version
        | sections: [
            struct!(section,
              key: "hero",
              position: 0,
              children: [],
              content: %Ash.Union{type: :hero, value: hero}
            )
          ]
      }
    else
      version
    end
  end

  defp opened(version, _pattern, _site), do: version

  defp made?(pattern, site) do
    function_exported?(site, :new_pages, 0) and not is_nil(site.new_pages()) and
      not Enum.any?(site.pages(), &(&1.pattern == pattern))
  end

  defp hero?(site),
    do: Enum.any?(site.components(), &(Billboard.Component.Info.component_key!(&1) == :hero))

  defp empty(site) do
    version =
      site.resources()[:version] ||
        raise ArgumentError,
              "#{inspect(site)} names no version resource. Add `version: MySite.Pages.Version` " <>
                "to the `resources:` of its `use Billboard.Site`, naming a module that does " <>
                "`use Billboard.Version`, or give it a `starter:`"

    struct!(version, status: :starter, sections: [])
  end
end
