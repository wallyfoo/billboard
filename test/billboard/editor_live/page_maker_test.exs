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
    assert render(lv) =~ "Made ADHD in girls."
    assert Directory.fetch("/adhd-in-girls").made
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
    refute has_element?(lv, "input#page-form-address")

    lv |> form("#page-form-fields", page: %{label: "Girls and ADHD"}) |> render_submit()
    assert has_element?(lv, "#page-picker-toggle", "Girls and ADHD")
    assert Directory.fetch("/adhd-in-girls").label == "Girls and ADHD"

    lv |> element("#page-delete") |> render_click()
    assert_patch(lv, Editor.path(Router, "/", []))
    refute has_element?(lv, "#page-tab-adhd-in-girls")
    assert Directory.fetch("/adhd-in-girls") == nil
  end
end
