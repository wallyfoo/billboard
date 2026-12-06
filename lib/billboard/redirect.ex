defmodule Billboard.Redirect do
  @moduledoc """
  An old address that forwards to a page's new one, so links to a page
  that has moved keep working (`Billboard.Redirects`). A site keeps them
  by naming the resource as `redirect:` in its `resources:`:

      defmodule MySite.Pages.Redirect do
        use Billboard.Redirect, site: MySite.Billboard
      end

  `table:` names its table, `"billboard_redirects"` by default, which
  holds one row to an old address (`<table>_unique_from_index`). Anyone
  may read them, and any actor point or remove one.

  `:point` makes the redirect from `from` to `to`, or, when `from`
  already forwards somewhere, points it at `to` instead. Both are paths
  on the site, such as `/adhd-in-girls` and `/services/adhd-in-girls`.
  Each change refreshes `Billboard.Cache`, whose snapshot holds them.
  """

  @doc false
  defmacro __using__(opts) do
    Billboard.Resource.only!(opts, [:site, :table], "Redirect")
    site = Billboard.Resource.site!(opts, __CALLER__, :redirect)
    table = Keyword.get(opts, :table, "billboard_redirects")

    quote do
      require unquote(site.module)

      use Ash.Resource,
        otp_app: unquote(site.otp_app),
        domain: unquote(site.domain),
        data_layer: AshPostgres.DataLayer,
        authorizers: [Ash.Policy.Authorizer],
        simple_notifiers: [Billboard.Notifier]

      @persist {:billboard_resource, :redirect}

      postgres do
        table unquote(table)
        repo unquote(site.repo)
      end

      actions do
        defaults [:read, :destroy]

        create :point do
          primary? true

          description "Forwards the old address `from` to `to`, or, if it forwards already, to `to` instead."

          accept [:from, :to]
          upsert? true
          upsert_identity :unique_from
          upsert_fields [:to, :updated_at]
          validate Billboard.Redirect.Addresses
        end
      end

      policies do
        policy action_type(:read) do
          authorize_if always()
        end

        policy action_type([:create, :update, :destroy]) do
          authorize_if actor_present()
        end
      end

      attributes do
        uuid_primary_key :id

        attribute :from, :string do
          public? true
          allow_nil? false
        end

        attribute :to, :string do
          public? true
          allow_nil? false
        end

        timestamps()
      end

      identities do
        identity :unique_from, [:from]
      end
    end
  end
end
