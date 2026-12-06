defmodule Billboard.SiteMapTest do
  @moduledoc """
  The page picker's rows, with and without a site map
  (`Billboard.SiteMap`).
  """
  # Makes pages, which refreshes the shared cache.
  use Billboard.Test.DataCase, async: false

  import Billboard.Test.Env

  alias Billboard.{Directory, SiteMap}

  setup :preserve_cache

  defp shape(rows) do
    Enum.map(rows, fn
      {:page, page, depth} -> {page.pattern, depth}
      {:heading, label, depth} -> {:heading, label, depth}
      {:divider, label} -> {:divider, label}
    end)
  end

  test "without a site map, the pages in order, then the library" do
    put_shop!(site_map: nil)

    assert shape(SiteMap.rows(Directory.pages())) ==
             [
               {"/", 0},
               {"/about", 0},
               {"/items/:slug", 0},
               {"/terms", 0},
               {:divider, nil},
               {nil, 0}
             ]
  end

  test "with one, home, the menu nested, the pages it leaves out, then the library" do
    put_shop!(site_map: Billboard.Test.SiteMap)

    assert shape(SiteMap.rows(Directory.pages())) == [
             {"/", 0},
             {:heading, "Services", 0},
             {"/about", 1},
             {"/terms", 0},
             {:divider, "Not in the menu"},
             {"/items/:slug", 0},
             {:divider, nil},
             {nil, 0}
           ]
  end

  test "places come from the site map, and a site without one offers none" do
    put_shop!(site_map: nil)
    assert SiteMap.places() == []
    assert SiteMap.place(%{pattern: "/x"}, "top", []) == :ok

    put_shop!(site_map: Billboard.Test.SiteMap)
    assert [{"Top of the menu", "top"} | _] = SiteMap.places()
    assert SiteMap.place(%{pattern: "/x"}, "", []) == :ok
  end
end
