defmodule Billboard.Sections.Reviews do
  @moduledoc """
  The published reviews, drawn by `Blocks.review_block/1`: one at
  display size, or a grid, showing `initial` at first and the rest in
  place. The section's anchor names each review (`#<anchor>-<id>`) and
  the Show all button (`#<anchor>-show-all`), which reveals the rest in
  the browser, with no round trip. With no reviews, it draws nothing at
  all.

  The reviews are the section's own (`Billboard.Parts.Review`), unless
  the site's `Billboard.Data` module gives it rows, by section key in the
  page's data (`ctx.data[key]`, from `Billboard.Resolver`): a list, even
  an empty one, which it draws in the order given, and its own wait
  unshown. Each row is a map, or a struct such as an Ash record, of
  `id`, `name`, `reviewed_on` (a `Date`, drawn as its month and year),
  and `quote`, all plain text but the date; a row may give `meta`, a
  line about them, in place of its date.

  In the open section, each of its own reviews is typed into in place,
  with its tools (`Parts.item_tools/1`), and every one shows, so none is
  hidden from the editor. A site's rows are never the editor's to change.
  """
  use Billboard.Renderer

  @doc "Draws the reviews."
  def render(assigns) do
    %{content: content, ctx: ctx} = assigns
    rows = rows(ctx, assigns.section.key)
    editing? = rows == nil and Words.editing?(ctx)
    reviews = rows || own(content.reviews, ctx)

    assigns =
      assign(assigns,
        reviews: reviews,
        editing?: editing?,
        count: length(reviews),
        initial: if(editing?, do: max(length(reviews), 1), else: content.initial),
        spec: if(editing?, do: EditorFields.narrowed(:reviews)[:reviews], else: []),
        note:
          if(content.note || Words.editing?(ctx),
            do: Words.text(ctx, "note", content.note, placeholder: "Note (optional)")
          )
      )

    ~H"""
    <Blocks.review_block
      :if={@reviews != []}
      id={@anchor}
      data-surface={@ctx.surface}
      class={Parts.section_class(@ctx)}
      reviews={@reviews}
      initial={@initial}
    >
      <:head>
        <Parts.head head={@content.head} ctx={@ctx} prefix={@anchor} />
      </:head>
      <:tools :let={review} :if={@editing?}>
        <Parts.item_tools path="reviews" index={review.index} count={@count} spec={@spec} />
      </:tools>
      <:note :if={@note}>{@note}</:note>
    </Blocks.review_block>
    """
  end

  # The site's rows for the section, when its data module gives a list,
  # or nil, for the section's own.
  defp rows(ctx, key) do
    case get_in(ctx, [:data, key]) do
      rows when is_list(rows) -> rows
      _none -> nil
    end
  end

  # The section's own reviews as the block draws them, each with its words
  # typed into in the open section.
  defp own(reviews, ctx) do
    for {review, i} <- Enum.with_index(reviews) do
      %{
        id: review.id,
        index: i,
        quote: Words.text(ctx, "reviews.#{i}.body", review.body),
        name:
          Words.text(ctx, "reviews.#{i}.name", review.name,
            markdown: false,
            placeholder: "Who said it (optional)"
          ),
        meta:
          Words.text(ctx, "reviews.#{i}.meta", review.meta,
            markdown: false,
            placeholder: "About them (optional)"
          )
      }
    end
  end

  @doc "Whether there are no reviews to draw, so `render/1` draws nothing."
  def empty?(_content, rows, _ctx) when is_list(rows), do: rows == []
  def empty?(content, _none, _ctx), do: content.reviews == []

  @doc "What the editor's stand-in says when `render/1` draws nothing."
  def nothing_to_show(_content, %{section: %{key: key}} = ctx) do
    if rows(ctx, key),
      do: "the site has no reviews to show here yet.",
      else: "it has no reviews. Open it and choose Add a review."
  end

  def nothing_to_show(_content, _ctx),
    do: "it has no reviews. Open it and choose Add a review."

  @doc "Its own reviews, once the site gives it rows, which stand in for them."
  def replaced_by_data(_content, rows) when is_list(rows), do: [:reviews]
  def replaced_by_data(_content, _rows), do: []

  @doc """
  The reviews' glyph: two quote blocks.
  """
  def glyph(assigns) do
    ~H"""
    <span class="grid flex-1 grid-cols-2 gap-1.5 p-0.5">
      <span :for={_review <- 1..2} class="flex gap-1 border border-bb-glyph-line px-1">
        <Glyph.quote_mark />
        <Glyph.bars class="flex-1" />
      </span>
    </span>
    """
  end
end
