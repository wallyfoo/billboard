defmodule Billboard.EditorLive.PageMakerTest do
  @moduledoc """
  The editor's New page, and Rename and Delete for a page the admin
  made, on a site with `new_pages:`.
  """
  # Makes pages, which refreshes the shared cache.
  use Billboard.Test.LiveCase, async: false

  import Billboard.Test.Env

  alias Billboard.{Directory, Editor}
  alias Billboard.Test.{Router, Shop}

  @opts [authorize?: false]

  setup :preserve_cache

  setup do
    put_shop!(new_pages: :free)
    Billboard.Cache.refresh()
    :ok
  end

  defp editor(pattern) do
    {:ok, lv, _html} = live(signed_in(build_conn()), Editor.path(Router, pattern, []))
    lv
  end

  defp new_page(lv) do
    lv |> element("#page-new") |> render_click()
    lv
  end

  defp type(lv, params, target),
    do: lv |> form("#page-form-fields", page: params) |> render_change(%{"_target" => target})

  test "a site without new_pages offers no New page" do
    put_shop!(new_pages: nil)
    refute has_element?(editor("/"), "#page-new")
  end

  test "New page makes a page from its name, and opens it" do
    lv = editor("/") |> new_page()
    assert has_element?(lv, "#page-form-title", "New page")

    type(lv, %{label: "ADHD in girls"}, ["page", "label"])
    assert has_element?(lv, "#page-form-address[value='/adhd-in-girls']")

    lv |> form("#page-form-fields", page: %{label: "ADHD in girls"}) |> render_submit()

    assert_patch(lv, Editor.path(Router, "/adhd-in-girls", []))
    refute has_element?(lv, "#page-form")
    assert has_element?(lv, "#page-picker-toggle", "ADHD in girls")
    assert has_element?(lv, "#page-tab-adhd-in-girls")
    assert Directory.fetch("/adhd-in-girls").made
  end

  test "a made page opens named, ready to publish, and is off the site until it is" do
    lv = editor("/") |> new_page()
    type(lv, %{label: "ADHD in girls"}, ["page", "label"])
    lv |> form("#page-form-fields", page: %{label: "ADHD in girls"}) |> render_submit()

    # Its name is its heading, so nothing is filler and Publish is ready.
    # The bar says it isn't on the site, and no message covers Publish.
    {:ok, draft} = Billboard.Pages.draft_for("/adhd-in-girls", @opts)
    assert [%{content: %{type: :hero, value: %{heading: "ADHD in girls"}}}] = draft.sections
    assert has_element?(lv, "#page-unpublished", "isn't on the site yet")
    refute has_element?(lv, "#commit-changes[disabled]")
    refute has_element?(lv, "#flash-info")
    assert Directory.for_route("/:slug", "/adhd-in-girls") == nil

    lv |> element("#commit-changes") |> render_click()

    assert has_element?(lv, "#flash-info", "ADHD in girls is on the site at /adhd-in-girls.")
    refute has_element?(lv, "#page-unpublished")
    assert Directory.for_route("/:slug", "/adhd-in-girls").label == "ADHD in girls"
  end

  test "with a site map, New page puts the page in the menu where it's told" do
    put_shop!(site_map: Billboard.Test.SiteMap)
    put_env_for_test(:billboard, :site_map_test_pid, self())

    lv = editor("/") |> new_page()
    assert has_element?(lv, "#page-form-place option[selected][value='top']")

    type(lv, %{label: "ADHD in girls", place: "services"}, ["page", "place"])
    type(lv, %{label: "ADHD in girls", place: "services"}, ["page", "label"])

    lv
    |> form("#page-form-fields", page: %{label: "ADHD in girls", place: "services"})
    |> render_submit()

    assert_receive {:placed, "/services/adhd-in-girls", "services"}
    assert has_element?(lv, "#page-tab-services-adhd-in-girls", "not on the site yet")
  end

  test "a menu that refuses a page says so, and the page stays made" do
    put_shop!(site_map: Billboard.Test.SiteMap)
    lv = editor("/") |> new_page()

    type(lv, %{label: "ADHD in girls"}, ["page", "label"])

    lv
    |> form("#page-form-fields", page: %{label: "ADHD in girls"})
    |> render_submit(%{"page" => %{"place" => "refuse"}})

    assert has_element?(lv, "#flash-error", "couldn't go in the menu")
    assert Directory.fetch("/adhd-in-girls").made
  end

  test "without a site map, New page asks nothing about a menu" do
    lv = editor("/") |> new_page()
    refute has_element?(lv, "#page-form-place")
  end

  test "an address typed into stops following the name" do
    lv = editor("/") |> new_page()

    type(lv, %{label: "ADHD", address: "girls-and-adhd"}, ["page", "address"])
    type(lv, %{label: "ADHD in girls", address: "/girls-and-adhd"}, ["page", "label"])

    assert has_element?(lv, "#page-form-address[value='/girls-and-adhd']")
  end

  test "a name and a free address are needed, and say why" do
    lv = editor("/") |> new_page()

    html =
      lv |> form("#page-form-fields", page: %{label: "", address: "/about"}) |> render_submit()

    assert html =~ "Give the page a name."
    assert html =~ "/about is already one of the site&#39;s addresses."

    html =
      lv
      |> form("#page-form-fields", page: %{label: "Pages", address: "/pages"})
      |> render_submit()

    assert html =~ "/pages is already one of the site&#39;s addresses."

    {:ok, _} = Shop.Pages.make_page(%{pattern: "/taken", label: "Taken"}, @opts)

    html =
      lv
      |> form("#page-form-fields", page: %{label: "Taken", address: "/taken"})
      |> render_submit()

    assert html =~ "There&#39;s already a page at that address."
  end

  test "Cancel closes the form, making nothing" do
    lv = editor("/") |> new_page()
    lv |> element("#page-form-cancel") |> render_click()

    refute has_element?(lv, "#page-form")
    assert Enum.count(Directory.pages(), & &1.made) == 0
  end

  test "a made page is renamed, and deleted; the site's own pages are neither" do
    {:ok, _} = Shop.Pages.make_page(%{pattern: "/adhd-in-girls", label: "ADHD in girls"}, @opts)

    refute has_element?(editor("/about"), "#page-rename")

    lv = editor("/adhd-in-girls")
    assert has_element?(lv, "#page-delete[data-confirm]")
    lv |> element("#page-rename") |> render_click()
    assert has_element?(lv, "input#page-form-address[value='/adhd-in-girls']")

    lv
    |> form("#page-form-fields", page: %{label: "Girls and ADHD", address: "/adhd-in-girls"})
    |> render_submit()

    assert has_element?(lv, "#page-picker-toggle", "Girls and ADHD")
    assert Directory.fetch("/adhd-in-girls").label == "Girls and ADHD"

    lv |> element("#page-delete") |> render_click()
    assert_patch(lv, Editor.path(Router, "/", []))
    refute has_element?(lv, "#page-tab-adhd-in-girls")
    assert Directory.fetch("/adhd-in-girls") == nil
  end

  test "Rename moves a made page to a new address, and the old one forwards there" do
    put_shop!(site_map: Billboard.Test.SiteMap)
    put_env_for_test(:billboard, :site_map_test_pid, self())
    {:ok, _} = Shop.Pages.make_page(%{pattern: "/adhd-in-girls", label: "ADHD in girls"}, @opts)

    lv = editor("/adhd-in-girls")
    lv |> element("#page-rename") |> render_click()
    assert has_element?(lv, "#page-form-title", "Rename or move this page")

    lv
    |> form("#page-form-fields",
      page: %{label: "ADHD in girls", address: "/services/adhd-in-girls"}
    )
    |> render_submit()

    assert_patch(lv, Editor.path(Router, "/services/adhd-in-girls", []))
    assert render(lv) =~ "Moved it to /services/adhd-in-girls. /adhd-in-girls forwards there."
    assert Directory.fetch("/services/adhd-in-girls").label == "ADHD in girls"
    assert Directory.fetch("/adhd-in-girls") == nil
    assert Billboard.Redirects.target("/adhd-in-girls") == "/services/adhd-in-girls"
    assert_received {:moved, "/adhd-in-girls", "/services/adhd-in-girls"}
  end

  test "a move to an address the page can't take says why, and moves nothing" do
    {:ok, _} = Shop.Pages.make_page(%{pattern: "/adhd-in-girls", label: "ADHD in girls"}, @opts)

    lv = editor("/adhd-in-girls")
    lv |> element("#page-rename") |> render_click()

    html =
      lv
      |> form("#page-form-fields", page: %{label: "ADHD in girls", address: "/about"})
      |> render_submit()

    assert html =~ "already one of the site"
    assert Directory.fetch("/adhd-in-girls").made
    assert Billboard.Redirects.all() == %{}
  end

  test "New page under a place with an address of its own takes it as its address's first part" do
    put_shop!(site_map: Billboard.Test.SiteMap)
    lv = editor("/") |> new_page()

    type(lv, %{label: "ADHD in girls", place: "services"}, ["page", "place"])
    assert has_element?(lv, "#page-form-address[value='/services/adhd-in-girls']")

    type(lv, %{label: "ADHD in girls", place: "top"}, ["page", "place"])
    assert has_element?(lv, "#page-form-address[value='/adhd-in-girls']")
  end
end
