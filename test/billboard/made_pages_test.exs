defmodule Billboard.MadePagesTest do
  @moduledoc """
  Pages the admin makes, on a site with `new_pages:`: made at an
  address `Billboard.Page.NewAddress` allows, listed with the site's
  own before the library, opened with the hero's placeholder, found on
  the catch-all route, renamed, and deleted with their versions.
  """
  # Refreshes the shared cache.
  use Billboard.Test.DataCase, async: false

  import Billboard.Test.Env

  alias Billboard.{Directory, Pages, Snapshot}
  alias Billboard.Page.NewAddress
  alias Billboard.Test.Shop

  @opts [authorize?: false]

  setup :preserve_cache

  setup do
    put_shop!(new_pages: :free)
    Billboard.Cache.refresh()
    :ok
  end

  defp make(pattern, label \\ "ADHD in girls"),
    do: Shop.Pages.make_page(%{pattern: pattern, label: label}, @opts)

  defp patterns, do: Enum.map(Directory.pages(), & &1.pattern)

  test "a made page joins the site's own, before the library, with the site's kind" do
    assert {:ok, page} = make("/adhd-in-girls")
    assert page.label == "ADHD in girls"

    assert patterns() == ["/", "/about", "/items/:slug", "/terms", "/adhd-in-girls", nil]

    assert %Directory.Page{label: "ADHD in girls", kind: :free, made: true} =
             Directory.fetch("/adhd-in-girls")

    refute Directory.fetch("/about").made
    refute Directory.declared?("/adhd-in-girls")
  end

  test "made pages are listed oldest first" do
    {:ok, _} = make("/first", "First")
    {:ok, _} = make("/second", "Second")

    assert Enum.take(patterns(), -3) == ["/first", "/second", nil]
  end

  test "a made page opens with the hero's placeholder, which is filler" do
    {:ok, _} = make("/adhd-in-girls")

    assert [%{key: "hero", content: %Ash.Union{type: :hero}}] =
             Snapshot.page(Billboard.Cache.snapshot(), "/adhd-in-girls").sections

    assert [%{content: %Ash.Union{type: :hero}}] = Pages.page_for("/adhd-in-girls").sections
  end

  test "an address must be one word or more, free, and the site's to give" do
    {:ok, _} = make("/taken")

    for {address, problem} <- [
          {"/", "give the page an address"},
          {"/Capitals", "lowercase"},
          {"/two//parts", "lowercase"},
          {"/trailing/", "lowercase"},
          {"/double--hyphen", "lowercase"},
          {"/about", "already one of the site's addresses"},
          {"/admin", "already one of the site's addresses"},
          {"/admin/pages-of-mine", "already one of the site's addresses"},
          {"/" <> String.duplicate("a", 100), "100 characters"}
        ] do
      assert NewAddress.problem(address) =~ problem, address
      assert {:error, _} = make(address)
    end

    assert {:error, %{errors: [%{field: :pattern}]}} = make("/taken")
    assert NewAddress.problem("/adhd-in-girls-2") == nil
    assert NewAddress.problem("/services/adhd-in-girls") == nil
    assert NewAddress.problem("/about/our-team") == nil
  end

  test "a page needs a name" do
    assert {:error, _} = make("/nameless", nil)
    assert {:error, _} = make("/nameless", "  ")
  end

  test "a site without new_pages makes none, and lists none" do
    {:ok, _} = make("/adhd-in-girls")
    put_shop!(new_pages: nil)

    assert NewAddress.problem("/other") =~ "doesn't make pages"
    assert {:error, _} = make("/other")
    refute "/adhd-in-girls" in patterns()
  end

  test "an address follows a page's name" do
    assert NewAddress.from_label("ADHD in girls") == "/adhd-in-girls"
    assert NewAddress.from_label("  Café & crèche: what’s on?  ") == "/cafe-creche-whats-on"
    assert NewAddress.from_label("Self-care -- basics") == "/self-care-basics"
  end

  test "an address follows a page's name after the part of the site it goes in" do
    assert NewAddress.from_label("ADHD in girls", "/services") == "/services/adhd-in-girls"
    assert NewAddress.from_label("ADHD in girls", "/services/") == "/services/adhd-in-girls"
    assert NewAddress.from_label("ADHD in girls", "/") == "/adhd-in-girls"
    assert NewAddress.from_label("ADHD in girls", nil) == "/adhd-in-girls"

    long = NewAddress.from_label(String.duplicate("word ", 30), "/" <> String.duplicate("b", 60))
    assert String.length(long) <= 100
    assert NewAddress.problem(long) == nil
  end

  test "the catch-all route finds a published made page by its path, and a site's page by its route" do
    {:ok, _} = make("/adhd-in-girls")
    assert Directory.for_route("/:slug", "/adhd-in-girls") == nil

    {:ok, _} =
      Pages.put_page("/adhd-in-girls", [%{type: :hero, content: %{heading: "Girls"}}], @opts)

    assert Pages.published?("/adhd-in-girls")
    assert Directory.for_route("/:slug", "/adhd-in-girls").label == "ADHD in girls"
    assert Directory.for_route("/about", "/about").label == "About"
    assert Directory.for_route("/:slug", "/nowhere") == nil
  end

  test "a made page is renamed, and keeps its address" do
    {:ok, _} = make("/adhd-in-girls")

    assert {:ok, page} = Pages.rename_page("/adhd-in-girls", "Girls and ADHD", @opts)
    assert page.pattern == "/adhd-in-girls"
    assert Directory.fetch("/adhd-in-girls").label == "Girls and ADHD"
  end

  test "deleting a made page deletes its versions, and its address finds nothing" do
    {:ok, _} = make("/adhd-in-girls")

    {:ok, _} =
      Pages.put_page("/adhd-in-girls", [%{type: :hero, content: %{heading: "Girls"}}], @opts)

    assert Pages.page_for("/adhd-in-girls").status == :live

    assert :ok = Pages.delete_page("/adhd-in-girls", @opts)

    assert Directory.fetch("/adhd-in-girls") == nil
    assert Directory.for_route("/:slug", "/adhd-in-girls") == nil
    assert {:ok, nil} = Shop.Pages.fetch_page("/adhd-in-girls", @opts)
    assert Billboard.Test.Repo.query!("SELECT count(*) FROM billboard_versions").rows == [[0]]
  end

  test "a page from the site's own pages can't be renamed or deleted" do
    {:ok, _} = Pages.ensure_page("/about", @opts)

    assert {:error, _} = Pages.rename_page("/about", "About us", @opts)
    assert {:error, _} = Pages.delete_page("/about", @opts)
    assert {:error, _} = Pages.delete_page("/nowhere", @opts)
  end

  test "making, renaming, and deleting need an actor" do
    assert {:error, %Ash.Error.Forbidden{}} =
             Shop.Pages.make_page(%{pattern: "/x", label: "X"})
  end

  test "new_pages can't be the library's kind" do
    assert {:error, _} = Billboard.Site.Answers.check_new_pages(:library)
    assert {:ok, :free} = Billboard.Site.Answers.check_new_pages(:free)
  end
end
