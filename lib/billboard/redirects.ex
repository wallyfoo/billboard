defmodule Billboard.Redirects do
  @moduledoc """
  The site's old addresses, each forwarding to where its page went, on a
  site that keeps them (`redirect:` in `use Billboard.Site`'s
  `resources:`, a `Billboard.Redirect`).

  A made page that moves (`Billboard.Pages.move_page/3`) leaves one
  behind, and a site may point its own, such as when a page in its
  `pages do … end` moves in code. Visitors are sent on by
  `Billboard.Plugs.Redirect`, in the site's endpoint, with a permanent
  redirect, and the site's page LiveView sends on a visitor who follows a
  link within the site (`target/1`).

  An old address forwards to the newest address its page has, never
  through a chain of them: pointing a redirect at an address that
  forwards already moves the older ones along too. And an address a page
  holds is that page's: a redirect from it is set aside while the page
  is there, so a page made at an old address is found rather than
  forwarded.

  The redirects are read from `Billboard.Cache`'s snapshot, so finding
  one reads no database while the cache is full.
  """
  alias Billboard.{Cache, Site}

  @doc "Whether the site keeps redirects: whether it names a `redirect:` resource."
  @spec enabled?() :: boolean()
  def enabled?, do: Site.redirect_resource() != nil

  @doc """
  Where a visitor asking for `path` goes instead, or `nil` when `path`
  forwards nowhere: always `nil` on a site that keeps no redirects.
  """
  @spec target(String.t()) :: String.t() | nil
  def target(path) when is_binary(path), do: Map.get(Cache.snapshot().redirects, path)

  @doc "Every redirect, as a map from old address to new one."
  @spec all() :: %{String.t() => String.t()}
  def all, do: Cache.snapshot().redirects

  @doc """
  Forwards the old address `from` to `to`, in one transaction: redirects
  that forwarded to `from` forward to `to` instead, and a redirect from
  `to`, where the page now is, goes. Returns `{:ok, redirect}`, or
  `{:ok, nil}` on a site that keeps no redirects, which has nothing to
  point. `opts` are Ash's, such as `actor:`.
  """
  @spec point(String.t(), String.t(), keyword()) :: {:ok, struct() | nil} | {:error, term()}
  def point(from, to, opts \\ []) do
    case Site.redirect_resource() do
      nil -> {:ok, nil}
      resource -> Ash.transact(resource, fn -> point!(resource, from, to, opts) end)
    end
  rescue
    error in [Ash.Error.Invalid, Ash.Error.Forbidden, Ash.Error.Unknown] -> {:error, error}
  end

  # Older redirects to `from` move along to `to`, and any from `to`,
  # where the page now is, goes: so a page that moves back to an address
  # it left is found there again.
  defp point!(resource, from, to, opts) do
    redirects = Ash.read!(resource, read_opts(opts))

    for %{from: older, to: ^from} <- redirects, older != to do
      resource |> Ash.Changeset.for_create(:point, %{from: older, to: to}, opts) |> Ash.create!()
    end

    for %{from: ^to} = left <- redirects, do: Ash.destroy!(left, opts)

    resource
    |> Ash.Changeset.for_create(:point, %{from: from, to: to}, opts)
    |> Ash.create!()
  end

  defp read_opts(opts), do: Keyword.take(opts, [:actor, :authorize?, :tenant])

  @doc """
  Stops `from` forwarding anywhere. Returns `:ok`, also when it didn't,
  and on a site that keeps no redirects.
  """
  @spec remove(String.t(), keyword()) :: :ok | {:error, term()}
  def remove(from, opts \\ []) do
    case Site.redirect_resource() do
      nil ->
        :ok

      resource ->
        with {:ok, redirects} <- Ash.read(resource, read_opts(opts)) do
          redirects
          |> Enum.filter(&(&1.from == from))
          |> Enum.reduce_while(:ok, fn redirect, :ok ->
            case Ash.destroy(redirect, opts) do
              :ok -> {:cont, :ok}
              error -> {:halt, error}
            end
          end)
        end
    end
  end
end
