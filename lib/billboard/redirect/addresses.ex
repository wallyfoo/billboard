defmodule Billboard.Redirect.Addresses do
  @moduledoc """
  Keeps a redirect (`Billboard.Redirect`) to two different paths on the
  site: each begins with one `/`, never `//`, which a browser reads as
  another site, and the old one, `from`, has no `?` or `#`,
  since a visitor's request is matched by its path alone.
  """
  use Ash.Resource.Validation

  alias Ash.Error.Changes.InvalidAttribute

  @impl true
  def validate(changeset, _opts, _context) do
    from = Ash.Changeset.get_attribute(changeset, :from)
    to = Ash.Changeset.get_attribute(changeset, :to)

    cond do
      not path?(from) or String.contains?(from, ["?", "#"]) ->
        problem(:from, "give the old address as a path on the site, such as /old-page")

      not path?(to) ->
        problem(:to, "give the new address as a path on the site, such as /new-page")

      from == to ->
        problem(:to, "an address can't forward to itself")

      true ->
        :ok
    end
  end

  # `//host/…` is another site's address to a browser, not a path, and
  # some browsers read a backslash after the first slash as a slash.
  defp path?("//" <> _rest), do: false
  defp path?("/" <> rest), do: not String.contains?(rest, "\\")
  defp path?(_other), do: false

  defp problem(field, message),
    do: {:error, InvalidAttribute.exception(field: field, message: message)}
end
