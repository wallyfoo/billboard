defmodule Billboard.Plugs.Redirect do
  @moduledoc """
  Sends a visitor who asks for an old address on to its page's new one
  (`Billboard.Redirects`), with a permanent redirect (301), keeping the
  request's query. Only a `GET` or `HEAD` is sent on; any other request,
  and any address that forwards nowhere, passes through untouched.

  It belongs in the site's endpoint, after its static files and before
  its router, so that an old address is sent on whichever of the site's
  routes it once matched, or none:

      plug Billboard.Plugs.Redirect
      plug MySiteWeb.Router

  On a site that keeps no redirects, it passes every request through.
  """
  @behaviour Plug

  import Plug.Conn

  @impl true
  def init(opts), do: opts

  @impl true
  def call(%Plug.Conn{method: method, request_path: path} = conn, _opts)
      when method in ["GET", "HEAD"] do
    case Billboard.Redirects.enabled?() && Billboard.Redirects.target(path) do
      to when is_binary(to) ->
        conn
        |> put_resp_header("location", with_query(to, conn.query_string))
        |> send_resp(301, "")
        |> halt()

      _none ->
        conn
    end
  end

  def call(conn, _opts), do: conn

  defp with_query(to, ""), do: to
  defp with_query(to, query), do: to <> if(String.contains?(to, "?"), do: "&", else: "?") <> query
end
