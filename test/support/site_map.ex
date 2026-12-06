defmodule Billboard.Test.SiteMap do
  @moduledoc """
  A site map for tests (`Billboard.SiteMap`): Services, a dropdown with
  no page of its own holding About, then Terms by an anchor. A page
  under Services takes an address under `/services`. A page placed in
  it is sent, as `{:placed, pattern, place}`, and one that moved, as
  `{:moved, from, to}`, to the process under `:billboard`'s
  `:site_map_test_pid`.
  """
  @behaviour Billboard.SiteMap

  @impl true
  def tree do
    [
      %{
        label: "Services",
        pattern: nil,
        children: [%{label: "About us", pattern: "/about", children: []}]
      },
      %{label: "Terms", pattern: "/terms#top", children: []}
    ]
  end

  @impl true
  def places, do: [{"Top of the menu", "top"}, {"Under Services", "services"}]

  @impl true
  def place(_page, "refuse", _opts), do: {:error, "the menu is full"}

  def place(page, place, _opts) do
    if pid = Application.get_env(:billboard, :site_map_test_pid),
      do: send(pid, {:placed, page.pattern, place})

    :ok
  end

  @impl true
  def address("services"), do: "/services"
  def address(_place), do: nil

  @impl true
  def moved(from, to, _opts) do
    if pid = Application.get_env(:billboard, :site_map_test_pid),
      do: send(pid, {:moved, from, to})

    :ok
  end
end
