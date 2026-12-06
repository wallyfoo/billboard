defmodule Billboard.Page.NewAddress do
  @moduledoc """
  Keeps a page the admin makes (`Billboard.Pages.make_page/2`), or moves
  (`Billboard.Pages.move_page/3`), to an address the site can give it:
  one or more parts of lowercase letters and digits, with single hyphens
  between words and a slash between parts, such as `/adhd-in-girls` or
  `/services/adhd-in-girls`, at most 100 characters, that isn't one
  of the site's own pages (`pages do … end`) and doesn't begin with a
  word billboard keeps for the site's own routes (`reserved/0`). The
  site must make pages at all (`new_pages:` in `use Billboard.Site`).

  The address's uniqueness among made pages is the page record's
  `unique_pattern` identity's. Whether the site's router sends the
  address to its catch-all route is the editor's to check, since only
  it knows the router (`Billboard.EditorLive`).
  """
  use Ash.Resource.Validation

  alias Ash.Error.Changes.InvalidAttribute

  @reserved ~w(admin api assets dev fonts images live phoenix uploads users)
  @longest 100
  @part "[a-z0-9]+(?:-[a-z0-9]+)*"

  @doc "The words no made page's address may begin with, which sites commonly route themselves."
  @spec reserved() :: [String.t()]
  def reserved, do: @reserved

  @doc """
  `nil` when `pattern` is an address a made page may take, else what's
  wrong with it, as the editor says it.
  """
  @spec problem(String.t() | nil) :: String.t() | nil
  def problem(pattern) do
    slug = String.trim_leading(pattern || "", "/")

    cond do
      is_nil(Billboard.Site.new_pages()) ->
        "this site doesn't make pages in the editor"

      slug == "" ->
        "give the page an address"

      String.length(pattern) > @longest ->
        "keep the address to #{@longest} characters"

      not Regex.match?(~r/\A#{@part}(?:\/#{@part})*\z/, slug) ->
        "use lowercase letters, numbers, and single hyphens, with a slash between parts, " <>
          "as in /adhd-in-girls or /services/adhd-in-girls"

      hd(String.split(slug, "/")) in @reserved or Billboard.Directory.declared?(pattern) ->
        "#{pattern} is already one of the site's addresses"

      true ->
        nil
    end
  end

  @doc """
  The address a page named `label` takes by default: its words,
  lowercased, joined by hyphens, as `"ADHD in girls"` takes
  `"/adhd-in-girls"`, after `under`, the address of the part of the
  site it goes in, when it has one (`Billboard.SiteMap.address/1`), as
  `"/services"` makes it `"/services/adhd-in-girls"`.
  """
  @spec from_label(String.t(), String.t() | nil) :: String.t()
  def from_label(label, under \\ nil)

  def from_label(label, under) when under in [nil, "", "/"], do: "/" <> slug(label)

  def from_label(label, under) do
    prefix = String.trim_trailing(under, "/")
    room = @longest - String.length(prefix) - 1
    prefix <> "/" <> (label |> slug() |> String.slice(0, room) |> String.trim_trailing("-"))
  end

  defp slug(label) do
    label
    |> String.normalize(:nfd)
    |> String.replace(~r/[^A-Za-z0-9\s-]/u, "")
    |> String.downcase()
    |> String.split(~r/[\s-]+/, trim: true)
    |> Enum.join("-")
    |> String.slice(0, 59)
    |> String.trim_trailing("-")
  end

  @impl true
  def validate(changeset, _opts, _context) do
    pattern = Ash.Changeset.get_attribute(changeset, :pattern)

    case problem(pattern) do
      nil -> :ok
      message -> {:error, InvalidAttribute.exception(field: :pattern, message: message)}
    end
  end
end
