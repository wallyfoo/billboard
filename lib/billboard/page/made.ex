defmodule Billboard.Page.Made do
  @moduledoc """
  Keeps renaming, moving, and deleting to the pages the admin made
  (`Billboard.Pages.make_page/2`), which have a `label`. A page from the
  site's `pages do … end`, and the shared-sections library, are the
  site's, in code.
  """
  use Ash.Resource.Validation

  alias Ash.Error.Changes.InvalidAttribute

  @impl true
  def validate(%{data: %{label: label}}, _opts, _context) when is_binary(label), do: :ok

  def validate(_changeset, _opts, _context),
    do:
      {:error,
       InvalidAttribute.exception(
         field: :pattern,
         message: "only a page made in the editor can be renamed, moved, or deleted there"
       )}
end
