defmodule Billboard.Components.Reviews do
  @moduledoc """
  Published reviews: one on its own, or a grid when there are more. Shows
  `initial` reviews at first, under a `head` (`Billboard.Parts.Head`,
  "What clients say" unless changed), with an optional `note` beneath.

  The reviews are its own `reviews` (`Billboard.Parts.Review`), typed
  into the editor, up to 24. A site whose data module gives the section
  rows, by section key in the page's data, draws those instead, and its
  own reviews wait unshown (`Billboard.Sections.Reviews` lists what each
  row holds).

  Billboard adds `component`, the union's tag, always `:reviews`;
  `Billboard.Component` explains why every component has one.
  """
  use Billboard.Component

  alias Billboard.Parts

  component do
    key :reviews
    label "Reviews"
    hint "Published reviews."
    category :data
    renderer Billboard.Sections.Reviews
    max 1

    part :head, Parts.Head, allow_nil?: false, default: %Parts.Head{heading: "What clients say"}
    parts :reviews, Parts.Review, max: 24
  end

  editor do
    field :head, as: :part, part: :head, item_label: "heading"
    words :note, as: :markdown, label: "Note", limit: 200
    field :initial, as: :number, label: "Reviews shown at first", min: 1, max: 24
    field :reviews, as: :list, part: :review, max: 24, item_label: "review"
  end

  attributes do
    attribute :note, :string, public?: true, constraints: [max_length: 300]

    attribute :initial, :integer do
      allow_nil? false
      default 6
      public? true
      constraints min: 1, max: 24
    end
  end
end
