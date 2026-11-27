defmodule Billboard.Sections.ReviewsTest do
  @moduledoc """
  Reviews draws the reviews typed into it (`Billboard.Parts.Review`)
  unless the site's data module gives it rows, which then win; open in
  the editor, each of its own is typed into in place, with its tools,
  and every one shows.
  """
  use ExUnit.Case, async: false

  import Billboard.Test.Env
  import Billboard.Test.Render

  alias Billboard.Components

  setup do
    put_site!(components: [Components.Hero, Components.Reviews])
  end

  @own [
    %{body: "Kind and clear.", name: "A parent", meta: "Assessment, 2026"},
    %{body: "I felt understood.", name: "Sam"},
    %{body: "Worth the wait."}
  ]

  @rows [%{id: "r1", name: "Ana", reviewed_on: ~D[2026-10-01], quote: "Lovely."}]

  defp reviews(attrs \\ %{}), do: section(:reviews, Map.merge(%{reviews: @own}, attrs))

  test "draws its own reviews while the site gives no rows" do
    html = visitor(reviews(), %{data: %{"s1" => nil}})

    assert html =~ "Kind and clear."
    assert html =~ "A parent"
    assert html =~ "Assessment, 2026"
    assert html =~ "Worth the wait."
    refute html =~ "contenteditable"
  end

  test "the site's rows win over its own" do
    html = visitor(reviews(), %{data: %{"s1" => @rows}})

    assert html =~ "Lovely."
    assert html =~ "October 2026"
    refute html =~ "Kind and clear."
  end

  test "names each of its own by its id, and shows `initial` at first" do
    section = reviews(%{initial: 1})
    [first, second, _] = section.content.value.reviews
    html = visitor(section)

    assert html =~ ~s(id="section-s1-#{first.id}")
    assert html =~ ~s(id="section-s1-#{second.id}")
    assert html =~ ~s(id="section-s1-show-all")
    assert html =~ "Show all 3"
  end

  test "open, each of its own is typed into in place, with its tools, and all show" do
    html = open(reviews(%{initial: 1}))

    for i <- 0..2, field <- ~w(body name meta) do
      assert html =~ ~s(id="words-s1-reviews-#{i}-#{field}"), "reviews.#{i}.#{field}"
    end

    assert html =~ "Who said it (optional)"
    assert html =~ "About them (optional)"
    assert html =~ ~s(id="section-item-reviews-2")
    refute html =~ ~s(data-overflow="true")
    refute html =~ "Show all"
  end

  test "open with the site's rows, they aren't typed into" do
    html = open(reviews(), %{data: %{"s1" => @rows}})

    assert html =~ "Lovely."
    refute html =~ "words-s1-reviews-0-body"
    refute html =~ "section-item-reviews"
  end

  test "draws nothing with no reviews of its own and no rows, and says why" do
    section = section(:reviews, %{})

    assert Billboard.Sections.empty?(section, %{data: %{}})
    refute Billboard.Sections.empty?(reviews(), %{data: %{}})
    refute Billboard.Sections.empty?(section, %{data: %{"s1" => @rows}})

    assert Billboard.Sections.Reviews.nothing_to_show(section.content.value, %{}) =~
             "Add a review"
  end

  test "a section stored before it had reviews of its own reads with none" do
    stored = %{"component" => "reviews", "initial" => 6, "head" => %{"heading" => "Said"}}

    assert {:ok, %Components.Reviews{reviews: []}} =
             Ash.Type.cast_stored(Components.Reviews, stored, [])
  end

  test "a new review is written over, and filler until it is" do
    assert Billboard.Sections.Parts.blank(:review) == %{"body" => "Your review"}
    assert :review in Billboard.Sections.Parts.parts()
  end
end
