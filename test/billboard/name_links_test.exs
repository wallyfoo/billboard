defmodule Billboard.NameLinksTest do
  @moduledoc """
  `Billboard.Pages.name_links/1`: every section with no link name takes
  its heading's, live and drafted alike, once.
  """
  use Billboard.Test.DataCase, async: false

  @moduletag :capture_log

  alias Billboard.Pages
  alias Billboard.Test.Shop

  @opts [authorize?: false]

  setup :preserve_cache

  defp anchors(version), do: Map.new(version.sections, &{&1.key, &1.anchor})

  setup do
    {:ok, _live} =
      Shop.Pages.put_page(
        "/about",
        [
          %{type: :hero, key: "hero", content: %{heading: "About us"}},
          %{type: :band, key: "visit", content: %{heading: "Visit *us*"}},
          %{type: :band, key: "named", anchor: "visit-us", content: %{heading: "Already"}},
          %{type: :band, key: "filler", content: %{heading: "Your band's heading"}}
        ],
        @opts
      )

    {:ok, _draft} = Shop.Pages.edit_page("/about", @opts)
    :ok
  end

  test "names each section from its heading, the same in its live version and its draft" do
    assert {:ok, named} = Pages.name_links()
    assert [%{page: "/about", key: "visit", to: "visit-us-2"}] = named

    live = Pages.page_for("/about")
    {:ok, draft} = Pages.draft_for("/about", @opts)

    for version <- [live, draft] do
      assert %{"hero" => nil, "visit" => "visit-us-2", "named" => "visit-us", "filler" => nil} =
               anchors(version)
    end
  end

  test "a dry run names nothing, and a second run finds nothing to name" do
    assert {:ok, [%{key: "visit"}]} = Pages.name_links(dry_run: true)
    assert anchors(Pages.page_for("/about"))["visit"] == nil

    assert {:ok, [_]} = Pages.name_links()
    assert {:ok, []} = Pages.name_links()
  end
end
