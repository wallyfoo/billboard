defmodule Billboard.Page.NewAddress do
  @moduledoc """
  Keeps a page the admin makes (`Billboard.Pages.make_page/2`) to an
  address the site can give it: one path segment of lowercase letters
  and digits, with single hyphens between words, such as
  `/adhd-in-girls`, at most 60 characters, that isn't one of the
  site's own pages (`pages do … end`) or a word billboard keeps for the
  site's own routes (`reserved/0`). The site must make pages at all
  (`new_pages:` in `use Billboard.Site`).

  The address's uniqueness among made pages is the page record's
  `unique_pattern` identity's. Whether the site's router sends the
  address to its catch-all route is the editor's to check, since only
  it knows the router (`Billboard.EditorLive`).
  """
  use Ash.Resource.Validation

  alias Ash.Error.Changes.InvalidAttribute

  @reserved ~w(admin api assets dev fonts images live phoenix uploads users)

  @doc "The words no made page may take, which sites commonly route themselves."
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

      String.length(pattern) > 60 ->
        "keep the address to 60 characters"

      not Regex.match?(~r/\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, slug) ->
        "use lowercase letters, numbers, and single hyphens, as in /adhd-in-girls"

      slug in @reserved or Billboard.Directory.declared?(pattern) ->
        "#{pattern} is already one of the site's addresses"

      true ->
        nil
    end
  end

  @doc """
  The address a page named `label` takes by default: its words,
  lowercased, joined by hyphens, as `"ADHD in girls"` takes
  `"/adhd-in-girls"`.
  """
  @spec from_label(String.t()) :: String.t()
  def from_label(label) do
    slug =
      label
      |> String.normalize(:nfd)
      |> String.replace(~r/[^A-Za-z0-9\s-]/u, "")
      |> String.downcase()
      |> String.split(~r/[\s-]+/, trim: true)
      |> Enum.join("-")
      |> String.slice(0, 59)
      |> String.trim_trailing("-")

    "/" <> slug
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
