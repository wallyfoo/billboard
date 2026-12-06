defmodule Billboard.Section.Changes.NameLink do
  @moduledoc """
  Gives a section its link name (`anchor`) from its heading, the first
  time it's saved with one written, so its link reads as the page's
  address and its heading: "Our team" makes `/about#our-team`, or
  `#our-team-2` when another section of the page has that one.

  A section that has a link name keeps it, so a link copied to it keeps
  working when its heading changes; the editor's Link name renames it.
  Filler, such as a new section's "Your heading", names nothing, nor
  does a save that sets the link name itself. A hero is the page's own
  `#page-hero`, and a shared section is drawn with its library
  section's, so neither takes one.
  """
  use Ash.Resource.Change

  require Ash.Query

  alias Billboard.Section.Validations.AnchorAvailable

  @longest 40

  @impl true
  def change(changeset, _opts, _context) do
    if is_nil(Ash.Changeset.get_attribute(changeset, :anchor)) and
         not Ash.Changeset.changing_attribute?(changeset, :anchor) do
      Ash.Changeset.before_action(changeset, &name/1)
    else
      changeset
    end
  end

  defp name(changeset) do
    case Ash.Changeset.get_attribute(changeset, :content) do
      %Ash.Union{type: type, value: value} ->
        case name(type, value, siblings(changeset)) do
          nil -> changeset
          anchor -> Ash.Changeset.force_change_attribute(changeset, :anchor, anchor)
        end

      _content ->
        changeset
    end
  end

  @doc """
  The link name a section of component `type` takes from its content
  `value`, a struct or its stored fields, by name, with `taken` the link
  names the page's other sections have: `nil` when it has no heading
  written, or is a hero or a shared section.
  """
  @spec name(atom(), map(), [String.t()]) :: String.t() | nil
  def name(type, _value, _taken) when type in [:hero, :shared, :retired], do: nil

  def name(type, value, taken) do
    with text when is_binary(text) <- heading(value),
         false <- text in Billboard.EditorLive.Filler.texts(),
         base when base != "" <- slug(text) do
      free(base, type, taken)
    else
      _none -> nil
    end
  end

  # The words a section is headed with: its head's heading, or its own
  # heading or title, as the stock components and a site's own keep them,
  # read from a struct or from its stored fields.
  defp heading(value) when is_map(value) do
    head = field(value, :head)

    Enum.find(
      [head && field(head, :heading), field(value, :heading), field(value, :title)],
      &(is_binary(&1) and String.trim(&1) != "")
    )
  end

  defp heading(_value), do: nil

  defp field(map, name) when is_map(map),
    do: Map.get(map, name) || Map.get(map, Atom.to_string(name))

  defp field(_value, _name), do: nil

  # Its words, lowercased and joined by hyphens, without the asterisks
  # that set a word in italic, starting with a letter, as an anchor must.
  defp slug(text) do
    text
    |> String.replace("*", "")
    |> String.normalize(:nfd)
    |> String.replace(~r/[^A-Za-z0-9\s-]/u, "")
    |> String.downcase()
    |> String.split(~r/[\s-]+/, trim: true)
    |> Enum.join("-")
    |> String.replace(~r/^[^a-z]+/, "")
    |> String.slice(0, @longest - 3)
    |> String.trim_trailing("-")
  end

  # The base, or the base numbered from 2, whichever is first free of the
  # page's other sections and of the ids the site keeps.
  defp free(base, type, siblings) do
    Stream.iterate(1, &(&1 + 1))
    |> Stream.map(&if(&1 == 1, do: base, else: "#{base}-#{&1}"))
    |> Enum.find(&(&1 not in siblings and not AnchorAvailable.taken?(&1, type)))
  end

  defp siblings(changeset) do
    version_id = Ash.Changeset.get_attribute(changeset, :version_id)
    id = Ash.Changeset.get_attribute(changeset, :id)

    changeset.resource
    |> Ash.Query.filter(version_id == ^version_id and id != ^id and not is_nil(anchor))
    |> Ash.Query.select([:anchor])
    |> Ash.read!(authorize?: false)
    |> Enum.map(& &1.anchor)
  end
end
