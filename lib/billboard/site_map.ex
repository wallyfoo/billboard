defmodule Billboard.SiteMap do
  @moduledoc """
  The site's menu, as the editor sees it: a site names one in
  `use Billboard.Site`, as `site_map: MySite.Pages.SiteMap`, when its
  pages sit in a menu the site keeps itself, such as a header with
  dropdowns.

  The editor's page picker then follows the menu (`tree/0`): its pages
  in the menu's order, a dropdown's pages under it, and an item that
  only opens a dropdown as a heading over them. The pages the menu
  doesn't list follow, then the library.

  On a site with `new_pages:`, New page also asks where the page goes
  in the menu (`places/0`), and the editor puts it there once it's made
  (`place/3`), so the admin makes a page and its link in one step. A
  place may also lend the page's address its first part (`address/1`),
  so a page under Services is at `/services/adhd-in-girls`. And when a
  made page moves (`Billboard.Pages.move_page/3`), the menu's links to
  it follow (`moved/3`).

      defmodule MySite.Pages.SiteMap do
        @behaviour Billboard.SiteMap

        @impl true
        def tree, do: [%{label: "Services", pattern: nil, children: [...]}, ...]

        @impl true
        def places, do: [{"Top-Level", "top"}, {"Under Services", "services"}]

        @impl true
        def place(page, "top", opts), do: MySite.Menu.add(page.label, page.pattern, nil, opts)

        @impl true
        def address("services"), do: "/services"
        def address(_place), do: nil

        @impl true
        def moved(from, to, opts), do: MySite.Menu.repoint(from, to, opts)
      end

  Without one, the picker lists the pages in order, and a made page goes
  in no menu.
  """

  require Logger

  @typedoc """
  An item in the menu: what it says, the address it leads to, which may
  carry an `#anchor`, or `nil` for one that only opens its children, and
  its children.
  """
  @type entry :: %{label: String.t(), pattern: String.t() | nil, children: [entry()]}

  @typedoc "A row of the page picker: a page at a depth, a heading over a dropdown's pages, or a divider before a group."
  @type row ::
          {:page, Billboard.Directory.Page.t(), non_neg_integer()}
          | {:heading, String.t(), non_neg_integer()}
          | {:divider, String.t() | nil}

  @doc "The menu, every item in it, hidden ones too, in order."
  @callback tree() :: [entry()]

  @doc """
  Where a new page may go in the menu, each as what the editor offers
  and a string `place/3` is given back, such as
  `{"Under Services", id}`, in the order offered. The first is chosen
  unless the admin chooses another, or "Not in the menu".
  """
  @callback places() :: [{String.t(), String.t()}]

  @doc """
  Puts the page the admin just made in the menu at `place`, one of
  `places/0`'s, with `opts` the editor's `actor:`.
  """
  @callback place(Billboard.Directory.Page.t(), place :: String.t(), opts :: keyword()) ::
              :ok | {:error, term()}

  @doc """
  The address a page made at `place` begins with, such as `"/services"`
  for one under Services, so its own address is the rest
  (`Billboard.Page.NewAddress.from_label/2`): `nil` for one at the top.
  Optional: without it, every made page's address is its name alone.
  """
  @callback address(place :: String.t()) :: String.t() | nil

  @doc """
  Points the menu's links to `from`, where a made page was, at `to`,
  where it moved (`Billboard.Pages.move_page/3`), with `opts` the
  editor's `actor:`. Optional: without it, the menu's old links reach the
  page by its redirect, on a site that keeps them.
  """
  @callback moved(from :: String.t(), to :: String.t(), opts :: keyword()) ::
              :ok | {:error, term()}

  @optional_callbacks address: 1, moved: 3

  @doc "Where a new page may go (`places/0`), or none for a site without a site map."
  @spec places() :: [{String.t(), String.t()}]
  def places do
    case Billboard.Site.site_map() do
      nil -> []
      site_map -> site_map.places()
    end
  end

  @doc "Puts `page` in the menu at `place`, or nowhere when `place` is `nil` or empty."
  @spec place(Billboard.Directory.Page.t(), String.t() | nil, keyword()) :: :ok | {:error, term()}
  def place(_page, place, _opts) when place in [nil, ""], do: :ok

  def place(page, place, opts) do
    case Billboard.Site.site_map() do
      nil -> :ok
      site_map -> site_map.place(page, place, opts)
    end
  end

  @doc """
  The address a new page at `place` begins with (`address/1`), or `nil`
  for one with none, at the top, or not in the menu.
  """
  @spec address(String.t() | nil) :: String.t() | nil
  def address(place) when place in [nil, ""], do: nil

  def address(place) do
    with site_map when site_map != nil <- Billboard.Site.site_map(),
         true <- Code.ensure_loaded?(site_map) and function_exported?(site_map, :address, 1) do
      site_map.address(place)
    else
      _none -> nil
    end
  end

  @doc """
  Tells the site's menu that the made page at `from` moved to `to`
  (`moved/3`). A menu that can't follow is logged, not returned: the
  page has moved, and its redirect, on a site that keeps them, still
  reaches it.
  """
  @spec moved(String.t(), String.t(), keyword()) :: :ok
  def moved(from, to, opts) do
    with site_map when site_map != nil <- Billboard.Site.site_map(),
         true <- Code.ensure_loaded?(site_map) and function_exported?(site_map, :moved, 3),
         {:error, error} <- site_map.moved(from, to, opts) do
      Logger.warning("The menu couldn't follow the page from #{from} to #{to}: #{inspect(error)}")
    end

    :ok
  end

  @doc """
  The page picker's rows for `pages` (`Billboard.Directory.pages/0`).
  With a site map, the home page first unless the menu holds it, then
  the menu's pages, nested as the menu nests them, each page once, then
  the pages the menu leaves out, then the library. Without one, the
  pages in order, then the library.
  """
  @spec rows([Billboard.Directory.Page.t()]) :: [row()]
  def rows(pages) do
    case Billboard.Site.site_map() do
      nil -> flat(pages)
      site_map -> nested(pages, site_map.tree())
    end
  end

  defp flat(pages) do
    {library, own} = Enum.split_with(pages, &is_nil(&1.pattern))
    Enum.map(own, &{:page, &1, 0}) ++ library_rows(library)
  end

  defp nested(pages, tree) do
    {library, own} = Enum.split_with(pages, &is_nil(&1.pattern))
    by_pattern = Map.new(own, &{&1.pattern, &1})
    in_menu = tree |> patterns() |> MapSet.new()

    {home, seen} =
      case by_pattern do
        %{"/" => home} ->
          if "/" in in_menu, do: {[], MapSet.new()}, else: {[{:page, home, 0}], MapSet.new(["/"])}

        _none ->
          {[], MapSet.new()}
      end

    {menu, seen} = entries(tree, 0, by_pattern, seen)
    rest = Enum.reject(own, &MapSet.member?(seen, &1.pattern))

    rest_rows =
      if rest == [],
        do: [],
        else: [{:divider, "Not in the menu"} | Enum.map(rest, &{:page, &1, 0})]

    home ++ menu ++ rest_rows ++ library_rows(library)
  end

  # Each entry's page, once, or a heading over its children when it has
  # no page of its own and they have some; an entry with neither is left out.
  defp entries(entries, depth, by_pattern, seen) do
    Enum.flat_map_reduce(entries, seen, fn entry, seen ->
      page = Map.get(by_pattern, without_anchor(entry.pattern))
      own? = page != nil and not MapSet.member?(seen, page.pattern)
      seen = if own?, do: MapSet.put(seen, page.pattern), else: seen
      {children, seen} = entries(Map.get(entry, :children, []), depth + 1, by_pattern, seen)

      rows =
        cond do
          own? -> [{:page, page, depth} | children]
          children != [] -> [{:heading, entry.label, depth} | children]
          true -> []
        end

      {rows, seen}
    end)
  end

  defp patterns(tree),
    do: Enum.flat_map(tree, &[without_anchor(&1.pattern) | patterns(Map.get(&1, :children, []))])

  # The page an item leads to, without its anchor.
  defp without_anchor(nil), do: nil
  defp without_anchor(pattern), do: pattern |> String.split("#", parts: 2) |> hd()

  defp library_rows([]), do: []
  defp library_rows(library), do: [{:divider, nil} | Enum.map(library, &{:page, &1, 0})]
end
