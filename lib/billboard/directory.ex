defmodule Billboard.Directory do
  @moduledoc """
  The pages the builder knows, keyed by route pattern, as the site's
  `pages` section lists them (`Billboard.Site`). The shared-sections
  library is `nil`. A page's `kind` decides which components it may use
  (`Billboard.Catalogue`), and a fixed page lists the sections it must
  have, in order (`Billboard.Directory.Page`).

  On a site with `new_pages:`, the pages the admin made in the editor
  (`Billboard.Pages.make_page/2`) follow the site's own, oldest first,
  before the library. They come from `Billboard.Cache`'s snapshot, so
  listing them reads no database while the cache is full. The site's
  catch-all route finds one by its address (`for_route/2`).
  """
  alias Billboard.Directory.Page

  @doc "Every page, in the order the admin lists them: the site's own, then the made ones, then the library."
  @spec pages() :: [Page.t()]
  def pages do
    case Billboard.Site.new_pages() do
      nil -> Billboard.Site.pages()
      _kind -> with_made(Billboard.Site.pages(), Billboard.Cache.snapshot().made)
    end
  end

  @doc false
  # The site's pages with `made` among them, before the library.
  # `Billboard.Snapshot` builds its starters from this, since it can't
  # read the cache it's building.
  def with_made(pages, []), do: pages

  def with_made(pages, made) do
    {library, own} = Enum.split_with(pages, &is_nil(&1.pattern))
    own ++ made ++ library
  end

  @doc "Whether `pattern` is one of the site's own pages, in its `pages do … end`."
  @spec declared?(String.t() | nil) :: boolean()
  def declared?(pattern), do: Enum.any?(Billboard.Site.pages(), &(&1.pattern == pattern))

  @doc """
  The page a visitor's request is for, given the pattern of the route
  it matched and its path: the site's page for that route, or, on its
  catch-all route (such as `live "/*path", PageLive`), the made page at
  that path, once it's been published. `nil` when it's neither, which
  the site's page draws as not found (`Billboard.PageNotFound`): a made
  page stays off the site until its first publish.
  """
  @spec for_route(String.t(), String.t()) :: Page.t() | nil
  def for_route(route, path) do
    case fetch(route) do
      %Page{made: false} = page -> page
      _none -> Enum.find(pages(), &(&1.made and &1.pattern == path and published?(path)))
    end
  end

  defp published?(pattern), do: Billboard.Pages.published?(pattern)

  @doc "The page for route `pattern` (`nil` for the library), or `nil`."
  @spec fetch(String.t() | nil) :: Page.t() | nil
  def fetch(pattern), do: Enum.find(pages(), &(&1.pattern == pattern))

  @doc "Whether the page for route `pattern` has fixed sections. An unknown page has none."
  @spec fixed?(String.t() | nil) :: boolean()
  def fixed?(pattern) do
    case fetch(pattern) do
      %Page{fixed: fixed} -> is_list(fixed)
      nil -> false
    end
  end

  @doc "The page for route `pattern`. Raises `ArgumentError` for an unknown one."
  @spec fetch!(String.t() | nil) :: Page.t()
  def fetch!(pattern),
    do:
      fetch(pattern) ||
        raise(
          ArgumentError,
          "no builder page for #{inspect(pattern)}. Add `page #{inspect(pattern)}, …` to the " <>
            "site's `pages do`, or open one it has"
        )

  @doc """
  The page the editor opens when it's given none: `/`, or else the
  site's first page that isn't the library. Raises, naming the fix,
  for a site whose only page is the library.
  """
  @spec home!() :: Page.t()
  def home! do
    pages = pages()

    Enum.find(pages, &(&1.pattern == "/")) ||
      Enum.find(pages, &(&1.kind != :library)) ||
      raise ArgumentError,
            "#{inspect(Billboard.Site.get!())} has no page for the editor to open. " <>
              "Declare `page \"/\", …` in the site's `pages do`"
  end
end
