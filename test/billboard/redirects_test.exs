defmodule Billboard.RedirectsTest do
  @moduledoc """
  Old addresses forwarding to new ones (`Billboard.Redirects`): pointed
  by hand or left by a made page that moves, each straight to where the
  page is now, set aside while a page holds the old address, and sent on
  by `Billboard.Plugs.Redirect`.
  """
  # Refreshes the shared cache.
  use Billboard.Test.DataCase, async: false

  import Billboard.Test.Env
  import Plug.Test

  alias Billboard.{Directory, Pages, Redirects}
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

  test "a site with a redirect resource keeps redirects" do
    assert Redirects.enabled?()
    assert Redirects.all() == %{}
    assert Redirects.target("/nowhere") == nil
  end

  test "an old address forwards to its new one" do
    assert {:ok, %{from: "/old", to: "/new"}} = Redirects.point("/old", "/new", @opts)
    assert Redirects.target("/old") == "/new"
    assert Redirects.all() == %{"/old" => "/new"}
  end

  test "pointing an address again points it somewhere else, once" do
    {:ok, _} = Redirects.point("/old", "/new", @opts)
    {:ok, _} = Redirects.point("/old", "/newer", @opts)
    assert Redirects.all() == %{"/old" => "/newer"}
  end

  test "older addresses move along, so none forwards through another" do
    {:ok, _} = Redirects.point("/a", "/b", @opts)
    {:ok, _} = Redirects.point("/b", "/c", @opts)
    assert Redirects.all() == %{"/a" => "/c", "/b" => "/c"}
  end

  test "moving back to an address takes away the redirect from it" do
    {:ok, _} = Redirects.point("/a", "/b", @opts)
    {:ok, _} = Redirects.point("/b", "/a", @opts)
    assert Redirects.all() == %{"/b" => "/a"}
  end

  test "a redirect is between two paths on the site" do
    for {from, to} <- [
          {"/same", "/same"},
          {"old", "/new"},
          {"/old?x=1", "/new"},
          {"/old#top", "/new"},
          {"/old", "new"},
          {"/old", "//elsewhere.example/page"},
          {"/old", "/\\elsewhere.example/page"},
          {"/old", "https://elsewhere.example/page"}
        ] do
      assert {:error, _} = Redirects.point(from, to, @opts), "#{from} -> #{to}"
    end

    assert Redirects.all() == %{}
  end

  test "pointing a redirect needs an actor" do
    assert {:error, %Ash.Error.Forbidden{}} = Redirects.point("/old", "/new")
  end

  test "an address a page holds is the page's, not a redirect's" do
    {:ok, _} = Redirects.point("/adhd-in-girls", "/elsewhere", @opts)
    assert Redirects.target("/adhd-in-girls") == "/elsewhere"

    {:ok, _} = make("/adhd-in-girls")
    assert Redirects.target("/adhd-in-girls") == nil

    {:ok, _} = Redirects.point("/about", "/elsewhere", @opts)
    assert Redirects.target("/about") == nil
  end

  test "a redirect removed forwards nowhere" do
    {:ok, _} = Redirects.point("/old", "/new", @opts)
    assert :ok = Redirects.remove("/old", @opts)
    assert Redirects.target("/old") == nil
    assert :ok = Redirects.remove("/never", @opts)
  end

  describe "move_page/3" do
    test "moves a made page, and its old address forwards to the new one" do
      put_shop!(site_map: Billboard.Test.SiteMap)
      put_env_for_test(:billboard, :site_map_test_pid, self())
      {:ok, _} = make("/adhd-in-girls")

      {:ok, _} =
        Pages.put_page("/adhd-in-girls", [%{type: :hero, content: %{heading: "Girls"}}], @opts)

      assert {:ok, %{pattern: "/services/adhd-in-girls"}} =
               Shop.Pages.move_page("/adhd-in-girls", "/services/adhd-in-girls", @opts)

      assert Directory.fetch("/adhd-in-girls") == nil
      assert Directory.fetch("/services/adhd-in-girls").label == "ADHD in girls"
      assert Pages.published?("/services/adhd-in-girls")
      assert Redirects.target("/adhd-in-girls") == "/services/adhd-in-girls"
      assert_received {:moved, "/adhd-in-girls", "/services/adhd-in-girls"}
    end

    test "a page that moves twice forwards both old addresses to the newest" do
      {:ok, _} = make("/one")
      {:ok, _} = Shop.Pages.move_page("/one", "/two", @opts)
      {:ok, _} = Shop.Pages.move_page("/two", "/three", @opts)
      assert Redirects.all() == %{"/one" => "/three", "/two" => "/three"}

      {:ok, _} = Shop.Pages.move_page("/three", "/one", @opts)
      assert Redirects.all() == %{"/two" => "/one", "/three" => "/one"}
    end

    test "won't move a page to an address it can't take, or the site's own page" do
      {:ok, _} = make("/adhd-in-girls")
      {:ok, _} = make("/taken", "Taken")

      assert {:error, _} = Shop.Pages.move_page("/adhd-in-girls", "/about", @opts)
      assert {:error, _} = Shop.Pages.move_page("/adhd-in-girls", "/taken", @opts)
      assert {:error, _} = Shop.Pages.move_page("/adhd-in-girls", "/Not Allowed", @opts)
      assert {:error, _} = Shop.Pages.move_page("/about", "/about-us", @opts)
      assert Directory.fetch("/adhd-in-girls").made
      assert Redirects.all() == %{}
    end
  end

  describe "Billboard.Plugs.Redirect" do
    defp request(method, path) do
      conn(method, path) |> Billboard.Plugs.Redirect.call(Billboard.Plugs.Redirect.init([]))
    end

    test "sends an old address on, for good, keeping its query" do
      {:ok, _} = Redirects.point("/old", "/new", @opts)

      conn = request(:get, "/old?utm=mail")
      assert conn.halted
      assert conn.status == 301
      assert Plug.Conn.get_resp_header(conn, "location") == ["/new?utm=mail"]

      assert request(:head, "/old").status == 301
    end

    test "lets every other request through" do
      {:ok, _} = Redirects.point("/old", "/new", @opts)

      refute request(:post, "/old").halted
      refute request(:get, "/new").halted
      refute request(:get, "/elsewhere").halted
    end
  end
end
