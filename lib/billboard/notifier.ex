defmodule Billboard.Notifier do
  @moduledoc """
  After a change to a version or a section commits, tells the page's
  editors (`Billboard.Pages.subscribe_page/1`). When the change made a
  version live, it also refreshes `Billboard.Cache`, which redraws open
  public pages. A commit deletes the old live version before it makes
  the draft live, in the same transaction, so refreshing once, on
  `:make_live`, covers both. Live sections never change, so a section
  change never touches the cache.

  If telling them fails, the cache is emptied instead, so the next read
  rebuilds it rather than serving an old page.

  A page the admin makes, renames, moves, or deletes refreshes the cache
  too, since the snapshot lists the made pages, and so does any change to
  a redirect (`Billboard.Redirect`), since the snapshot holds them.

  It belongs only on the page, version, section, and redirect resources billboard
  writes, which carry it already. On a site's own resource it fails, and logs
  that the site wants `Billboard.CacheNotifier` there instead.
  """
  use Ash.Notifier

  require Logger

  alias Billboard.Cache

  # The actions after which visitors' pages change: a version made live,
  # and a page the admin made, renamed, moved, or deleted.
  @refreshes [version: :make_live, page: :make, page: :rename, page: :move, page: :unmake]

  @impl true
  def notify(%Ash.Notifier.Notification{resource: resource, action: action, data: data}) do
    case Billboard.Resource.kind(resource) do
      :redirect -> Cache.refresh()
      kind -> tell(kind, resource, action, data)
    end

    :ok
  rescue
    error -> failed(error)
  end

  defp tell(kind, resource, action, data) do
    case page(kind, resource, data) do
      {:ok, %{pattern: pattern}} ->
        Phoenix.PubSub.broadcast(
          Billboard.Site.pubsub!(),
          Billboard.Pages.page_topic(pattern),
          {:page_draft_changed, pattern}
        )

        if {kind, action.name} in @refreshes, do: Cache.refresh()
        :ok

      {:ok, nil} ->
        :ok

      {:error, error} ->
        failed(error)
    end
  end

  # A record that has gone is nothing to tell anyone about (`{:ok, nil}`).
  # A section's version is gone when a discard or a commit deleted it, and
  # then the version's own notification tells the page. And when an action
  # in a transaction fails, Ash leaves the notifications of the writes it
  # rolled back queued in the process, and sends them with the next action
  # that process runs, even a plain read, for records that never existed.
  defp page(:page, _resource, page), do: {:ok, page}

  defp page(:version, resource, version),
    do:
      Ash.get(Billboard.Resource.related(resource, :page), version.page_id,
        authorize?: false,
        not_found_error?: false
      )

  defp page(nil, resource, _data) do
    raise ArgumentError,
          "Billboard.Notifier is on #{inspect(resource)}, which isn't a page, version, or " <>
            "section billboard writes. To refresh the cache when a site's own resource " <>
            "changes, use `simple_notifiers: [Billboard.CacheNotifier]` on it instead"
  end

  defp page(:section, resource, section) do
    case Ash.get(Billboard.Resource.related(resource, :version), section.version_id,
           load: [:page],
           authorize?: false,
           not_found_error?: false
         ) do
      {:ok, %{page: page}} -> {:ok, page}
      other -> other
    end
  end

  defp failed(error) do
    Logger.error("Pages notification failed: " <> Exception.message(error))
    Cache.invalidate()
  end
end
