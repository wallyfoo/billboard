defmodule Billboard.Parts.Review do
  @moduledoc """
  One of a Reviews section's own reviews: what was said, and optionally
  who said it and a line about them, such as when or for what. It's a
  quote (`Billboard.Parts.Quote`) that sits in a list, with room for a
  review's length.

  Billboard adds nothing to a part; a part in a list has an id, as
  `Billboard.Component` explains.
  """
  use Ash.Resource, data_layer: :embedded

  actions do
    defaults [:read, :destroy, create: :*, update: :*]
  end

  attributes do
    uuid_primary_key :id

    attribute :body, :string do
      allow_nil? false
      public? true
      constraints max_length: 600
    end

    attribute :name, :string, public?: true, constraints: [max_length: 40]
    attribute :meta, :string, public?: true, constraints: [max_length: 40]
  end
end
