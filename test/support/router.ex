defmodule Billboard.Test.Router do
  @moduledoc """
  The test site's routes: a probe, the page editor, and a catch-all
  for made pages, in a signed-in
  `live_session`, as a site's admin pages are, the editor mounted as a
  site mounts it.
  """
  use Phoenix.Router
  import Phoenix.LiveView.Router
  import Billboard.Editor.Router

  pipeline :browser do
    plug :fetch_session
    plug :fetch_live_flash
  end

  scope "/" do
    pipe_through :browser

    live_session :admin, on_mount: [{Billboard.Test.SignIn, :admin}] do
      live "/probe", Billboard.Test.ProbeLive
      billboard_editor "/pages", back: {"Admin", "/admin"}
      # The catch-all a site routes its made pages to, which the editor
      # checks a new page's address against.
      live "/:slug", Billboard.Test.ProbeLive
    end
  end
end
