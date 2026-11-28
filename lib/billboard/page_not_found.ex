defmodule Billboard.PageNotFound do
  @moduledoc """
  Raised by a site's page LiveView for an address its catch-all route
  matched that holds no page the admin made, or holds one no longer.
  Phoenix answers it with a 404 (`plug_status`), drawing the site's
  not-found page.
  """
  defexception [:path, plug_status: 404]

  @impl true
  def message(%{path: path}), do: "there is no page at #{path}"
end
