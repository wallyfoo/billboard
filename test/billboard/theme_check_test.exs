defmodule Billboard.ThemeCheckTest do
  @moduledoc """
  Stock sections draw only through billboard's theme, so they look
  right on any site: its colours, type, corners, and measures, and no
  colour, face, or corner a site might have of its own. The check is a
  guard, not an allowlist: it refuses what a site's palette looks like
  without knowing any site's names.
  """
  use ExUnit.Case, async: true

  alias Billboard.Test.ClassWords

  @theme Path.expand("../../assets/css/theme.css", __DIR__)

  describe "theme.css" do
    test "reads only --bb-* tokens" do
      assert foreign_vars(@theme, ~r/^bb-/) == []
    end

    test "names no colour of its own" do
      assert Regex.scan(~r/#[0-9a-fA-F]{3,8}\b|\b(?:rgba?|hsla?|oklch)\(/, File.read!(@theme)) ==
               []
    end

    # Each role's face, as Theming's Type table gives it. The quote has a
    # face of its own, which falls back to the heading's, so a site that
    # never sets it sees its quotes as before.
    test "sets each type role in its face, with the faces' fallbacks" do
      css = File.read!(@theme)
      heading = "var(--bb-font-heading, var(--bb-font-body))"

      faces = %{
        "display" => "var(--bb-font-display, #{heading})",
        "title" => heading,
        "heading" => heading,
        "subheading" => heading,
        "quote" => "var(--bb-font-quote, #{heading})",
        "lead" => "var(--bb-font-body)",
        "body" => "var(--bb-font-body)",
        "small" => "var(--bb-font-body)",
        "label" => "var(--bb-font-label, var(--bb-font-body))",
        "eyebrow" => "var(--bb-font-label, var(--bb-font-body))",
        "button" => "var(--bb-font-label, var(--bb-font-body))"
      }

      for {role, face} <- faces do
        [_, family] = Regex.run(~r/@utility bb-type-#{role} \{\n  font-family: ([^;]+);/, css)
        assert family == face, "bb-type-#{role} is set in #{family}, not #{face}"
      end
    end
  end

  # The editor's stylesheet draws its chrome from its own tokens, and
  # reaches the page only inside the editor's container (`.bb-editor`,
  # which `Billboard.Editor.Router` puts on the LiveView), so it can't
  # touch the site's own pages.
  @editor Path.expand("../../assets/css/editor.css", __DIR__)

  @edit_font ~s|var(--bb-edit-font, ui-sans-serif, system-ui, -apple-system, "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif)|
  @glyph_font ~s|var(--bb-edit-glyph-font, ui-serif, Georgia, "Times New Roman", serif)|

  describe "editor.css" do
    test "reads only the editor's tokens, and the page's gutter and padding" do
      allowed = ~r/^(bb-edit-[\w-]+|bb-gutter(-md)?|bb-section-pad(-md)?)$/
      assert foreign_vars(@editor, allowed) == []
    end

    test "scopes every rule under .bb-editor" do
      selectors = @editor |> File.read!() |> rule_selectors()

      assert ".bb-editor .bb-inline-words:hover" in selectors
      assert Enum.reject(selectors, &String.starts_with?(&1, ".bb-editor ")) == []
    end

    test "reads every rule's selectors, in @media and @layer too, but not the tokens' blocks" do
      css = """
      /* a comment { with braces }, .x { } */
      :root { --bb-edit-accent: blue; }
      :root .x { color: red; }
      @theme inline { --color-bb-edit: var(--bb-edit-accent); }
      @utility bb-edit-type-body { font: 16px; @variant md { font-size: 17px; } }
      .a, .b:is(.c, .d:not(.e)) > .f { color: red; }
      @media (hover: none), (max-width: 47.99rem) { .g:hover { color: red; } }
      @layer base { .h
        .i { outline: 0; } }
      @keyframes pop { from { opacity: 0; } }
      """

      assert rule_selectors(css) == [
               ":root .x",
               ".a",
               ".b:is(.c, .d:not(.e)) > .f",
               ".g:hover",
               ".h .i"
             ]

      assert [{["@layer base"], [".h .i"]}] = Enum.filter(rules(css), &(elem(&1, 0) != []))
    end

    # In the base layer, so every `focus-visible:` utility beats it, and
    # a text field keeps its underline with no ring. It rings the bar and
    # what the editor marks as its own, but not a site's button the open
    # section marks to open its popover (`.bb-edit-action`), which sits
    # on the site's ground and takes the site's ring (the next test).
    test "rings the editor's own UI in its blue, in the base layer" do
      layered = for {["@layer base"], selectors} <- rules(File.read!(@editor)), do: selectors

      assert layered == [
               [
                 ".bb-editor :is(#editor-bar, [data-editor-ui]:not(.bb-edit-action)) :focus-visible",
                 ".bb-editor [data-editor-ui]:focus-visible"
               ]
             ]
    end

    # A site's button in the open section draws a dashed outline on
    # hover, unlayered, which would hide the site's own focus ring if it
    # were always on, so it's held off a focused one.
    test "leaves a focused site button in the open section the site's ring" do
      css = File.read!(@editor)
      selectors = rule_selectors(css)

      assert Enum.filter(selectors, &(&1 =~ ".bb-edit-action :is(a, button)")) == [
               ".bb-editor .bb-edit-action :is(a, button)",
               ".bb-editor .bb-edit-action :is(a, button):not(:focus-visible)",
               ".bb-editor .bb-edit-action :is(a, button):hover:not(:focus-visible)"
             ]

      assert [body] =
               Regex.run(~r/\.bb-editor \.bb-edit-action :is\(a, button\) \{([^}]*)\}/, css,
                 capture: :all_but_first
               )

      refute body =~ ~r/\boutline(-offset)?\s*:/
    end

    # The editor ships no fonts: a site that loads these faces gets them,
    # and another its own fallbacks.
    test "names its faces where it reads them, and sets none on :root" do
      css = File.read!(@editor)

      refute css =~ ~r/--bb-edit-(glyph-)?font\s*:/

      assert ~r/var\(--bb-edit-(?:glyph-)?font\b[^)]*\)/
             |> Regex.scan(css)
             |> List.flatten()
             |> Enum.uniq()
             |> Enum.sort() == Enum.sort([@edit_font, @glyph_font])
    end
  end

  # The stock files, under lib/billboard/sections: the stock renderers,
  # and the parts, blocks, words, buttons, glyphs, noise, and icons
  # they're drawn from, and the page, `lib/billboard/sections.ex`, which
  # sits beside that directory, not in it (`../sections.ex`), since it's
  # `Billboard.Sections` itself. The check reads their prose too, so
  # their comments and docs name the role, not a site's class.
  @web Path.expand("../../lib/billboard/sections", __DIR__)
  @stock ~w(buttons.ex voronoi.ex glyph.ex icons.ex blocks.ex words.ex parts.ex
            hero.ex band.ex points.ex text_media.ex details.ex reviews.ex news.ex
            columns.ex shared.ex ../sections.ex)

  # Tailwind's own type utilities, which set a size, weight, case,
  # tracking, leading, or style the theme's type roles should set.
  @type_utilities ~w(uppercase lowercase capitalize normal-case italic not-italic
                     font-thin font-extralight font-light font-normal font-medium font-semibold
                     font-bold font-extrabold font-black
                     text-xs text-sm text-base text-lg text-xl text-2xl text-3xl text-4xl
                     text-5xl text-6xl text-7xl text-8xl text-9xl)

  test "refuses what a site's classes look like, and passes the theme's" do
    site =
      ~s(text-white bg-slate-100 border-t-brand md:hover:text-primary/60 ring-offset-base
         divide-y-rule rounded-lg font-display font-sans type-h1 measure-body
         surface-dark hairline-rule text-sm leading-tight --site-ink from-white via-black
         to-slate-900 shadow-white/10 drop-shadow-white text-shadow-black/50 caret-white
         inset-ring-white placeholder-white)

    assert site
           |> ClassWords.words()
           |> Enum.reject(&(&1 == ""))
           |> Enum.reject(&stock_offence?/1) ==
             []

    # An arbitrary colour reads as its hex.
    assert Enum.any?(ClassWords.words("fill-[#fff]"), &stock_offence?/1)

    # Or by what it is inside its brackets.
    for class <- ~w|bg-[rgb(0_0_0)] text-[hsl(0_0%_100%)] fill-[oklch(0.5_0.1_20)]
                    bg-[color-mix(in_oklab,var(--bb-ink)_50%,transparent)]
                    text-[color:var(--bb-ink)] border-t-[white] md:hover:bg-[Crimson]| do
      assert arbitrary_colours(class) != [], class
    end

    # And an arbitrary property by its value, with or without a variant.
    for class <- ~w|[color:white] [background-color:Crimson] [fill:rgb(0_0_0)]
                    [--glow:oklch(0.5_0.1_20)] [border:1px_solid_red] md:hover:[color:navy]| do
      assert arbitrary_colours(class) != [], class
    end

    theme =
      ~s|text-bb-ink bg-transparent border-t-2 border-t border-dashed text-[13px] text-center
         outline-offset-2 decoration-1 stroke-none fill-current rounded-bb-card rounded-none
         font-bb-glyph bb-type-body bb-measure stroke-width="1.5" --bb-ink shadow-sm
         drop-shadow-none inset-shadow-xs text-shadow-lg from-10% via-50% to-90%
         caret-bb-ink ring-2 inset-ring-1 border-[length:var(--bb-button-border,1px)]
         transition-[color,text-decoration-color] aspect-[4/3] text-[20px]
         [color:var(--bb-ink)] [text-wrap:balance] [mask-type:luminance] [--bb-gap:2px]|

    assert theme |> ClassWords.words() |> Enum.filter(&stock_offence?/1) == []
    assert arbitrary_colours(theme) == []
  end

  for file <- @stock do
    test "#{file} draws only through the theme" do
      path = Path.join(@web, unquote(file))

      assert offences(path, offence(unquote(file))) == []
      assert path |> File.read!() |> arbitrary_colours() == []
    end
  end

  # Everything the editor draws: its controls, its section editor, and
  # the rest under `editor/` and `editor_live/`, and `editor.ex` and
  # `editor_live.ex` beside them, found by glob so a new file joins the
  # check, and the fields it draws that it doesn't type into on the page.
  # It reads neither a site's classes nor billboard's theme, only its own
  # tokens: its colours are `bb-edit-*` and `bb-glyph-*`, its type
  # `bb-edit-type-*`, its faces `font-bb-edit` and `font-bb-glyph`, and
  # its easing `ease-bb-edit`, and its shadows `shadow-bb-edit-popover`
  # and `shadow-bb-edit-palette`. It names no colour of its own, neither
  # a hex nor an arbitrary value that holds one (as its shadows once
  # did, `shadow-[0_8px_24px_rgb(0_0_0/0.18)]`), so its stylesheet's
  # tokens are all there is to change.
  @root Path.expand("../..", __DIR__)

  @editor_files Enum.sort(
                  Path.wildcard(Path.join(@root, "lib/billboard/editor/**/*.ex")) ++
                    Path.wildcard(Path.join(@root, "lib/billboard/editor_live/**/*.ex")) ++
                    Path.wildcard(Path.join(@root, "lib/billboard/{editor,editor_live}.ex")) ++
                    [Path.join(@root, "lib/billboard/sections/editor_fields.ex")]
                )

  test "the editor's files are found" do
    files = Enum.map(@editor_files, &Path.relative_to(&1, @root))

    for file <- ~w(lib/billboard/editor/components.ex lib/billboard/editor_live/section_editor.ex
                   lib/billboard/editor_live/palette.ex lib/billboard/sections/editor_fields.ex) do
      assert file in files
    end
  end

  test "the editor's check refuses the theme's corners, on every side or one" do
    for class <- ~w(rounded-bb-card rounded-t-bb-card rounded-tl-bb-field rounded-s-bb-button) do
      assert editor_offence?(class), class
    end

    for class <- ~w(rounded-full rounded-[6px] rounded-t-md) do
      refute editor_offence?(class), class
    end
  end

  test "the editor's check refuses a colour of its own, but not its shadows' tokens" do
    assert editor_offence?("#2e1428")
    assert arbitrary_colours("shadow-[0_8px_24px_rgb(0_0_0/0.18)]") != []

    assert arbitrary_colours(
             "shadow-[0_12px_32px_rgb(46_20_40/0.15),0_2px_6px_rgb(46_20_40/0.08)]"
           ) != []

    for class <- ~w(shadow-bb-edit-popover shadow-bb-edit-palette) do
      refute editor_offence?(class), class
      assert arbitrary_colours(class) == []
    end
  end

  # A shadow utility with no `--shadow-*` key in the stylesheet's
  # `@theme` builds nothing, so the popover or palette would lose its
  # shadow without a word.
  test "every shadow the editor draws is one its stylesheet defines" do
    drawn =
      for path <- @editor_files,
          class <- ClassWords.read(path),
          String.starts_with?(class, "shadow-bb-edit-"),
          uniq: true,
          do: class

    css = File.read!(@editor)

    assert Enum.sort(drawn) == ~w(shadow-bb-edit-palette shadow-bb-edit-popover)

    for class <- drawn, do: assert(css =~ "--#{class}: var(--bb-edit-", class)
  end

  for path <- @editor_files do
    test "#{Path.relative_to(path, @root)} draws only through the editor's tokens" do
      assert offences(unquote(path), &editor_offence?/1) == []
      assert unquote(path) |> File.read!() |> arbitrary_colours() == []
    end
  end

  # The editor's corners are its own, fixed ones, so it may round them as
  # it likes, but not with the theme's corners, which read the site's, on
  # every side or one (`rounded-t-bb-card`). It sets its own type, so
  # Tailwind's weights are its to use. Its motion is its own too, so it
  # takes neither the theme's easing nor its type roles, and an arbitrary
  # value may read only the editor's tokens. The one exception is
  # `bb-wrap`, which reads the page's content width and gutter, so the
  # page's issue strip lines up with the page, as the gutter exception in
  # the editor's stylesheet does. The old, unprefixed names of the theme
  # and of the editor's own utilities are out too, so they can't come
  # back.
  defp editor_offence?(class) do
    (site_class?(class) and not String.starts_with?(class, "rounded")) or
      ClassWords.colour?(class, ClassWords.theme_colours()) or
      String.starts_with?(class, "bb-type-") or Regex.match?(~r/^rounded(-[a-z]+)?-bb-/, class) or
      (class in ClassWords.theme_utilities() and class != "bb-wrap") or
      ClassWords.old_theme_name?(class) or ClassWords.old_editor_name?(class) or
      (Regex.match?(~r/^--[a-z]/, class) and not String.starts_with?(class, "--bb-edit-")) or
      hex?(class)
  end

  # Glyphs are the palette's thumbnails, editor chrome rather than the
  # site, and drawn at a fixed size, so their quote mark sets its own
  # with `text-[20px] leading-none`. They're exempt from the type check
  # by file, not by naming `leading-none`, since glyph.ex holds nothing
  # but glyphs, and an allowed name would let every stock renderer use
  # it. Each renderer's own `glyph/1` lays out glyph.ex's parts, and
  # keeps the full check. Icons' `hero-*` names need no exemption: none
  # is a colour, a corner, or a type.
  defp offence("glyph.ex"), do: &(stock_offence?(&1) and not type_utility?(&1))
  defp offence(_file), do: &stock_offence?/1

  defp offences(path, offence?) do
    path
    |> ClassWords.read()
    |> Enum.filter(offence?)
    |> Enum.uniq()
  end

  # A stock file names neither a site's classes, nor a custom property
  # but billboard's (the splitter pulls them out of arbitrary values such
  # as `duration-[var(--bb-duration)]`), nor a colour of its own, nor
  # Tailwind's own type, nor the old, unprefixed names of the theme and
  # the editor's utilities with a hyphen, so they can't come back (the
  # names test covers the plain words, such as `card`).
  defp stock_offence?(class) do
    site_class?(class) or ClassWords.old_theme_name?(class) or
      ClassWords.old_editor_name?(class) or
      (Regex.match?(~r/^--[a-z]/, class) and not String.starts_with?(class, "--bb-")) or
      hex?(class) or type_utility?(class)
  end

  # A colour written as a hex, as the splitter leaves it.
  defp hex?(class),
    do: Regex.match?(~r/^#(?:[0-9a-fA-F]{3,4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/, class)

  defp type_utility?(class) do
    class in @type_utilities or String.starts_with?(class, ["tracking-", "leading-"])
  end

  # What a site's own classes look like: a colour that isn't the theme's,
  # a typeface that isn't billboard's, a corner but the theme's four, and
  # a type role, measure, surface, or hairline without the bb- prefix.
  defp site_class?(class) do
    foreign_colour?(class) or foreign_face?(class) or
      (String.starts_with?(class, "rounded") and
         class not in ~w(rounded-bb-card rounded-bb-button rounded-bb-photo rounded-bb-field
                         rounded-none)) or
      String.starts_with?(class, ~w(type- measure- surface- hairline-))
  end

  # A colour utility, as in `text-white`, `bg-slate-100`, or
  # `border-t-brand`, whose colour isn't billboard's (`bb-…`),
  # `transparent`, `current`, or `inherit`. What follows the utility, and
  # a side (`border-t`, `divide-x`) or `ring-offset`, is a colour unless
  # it's one of the utility's other values: a size (`text-[13px]` reads
  # as `text-` here, so it never matches), a width (`border-2`), a side,
  # or a keyword (`text-center`, `border-dashed`, `outline-offset-2`).
  # A word that ends in `=` is an attribute, as in an SVG's
  # `stroke-width="1.5"`, not a class.
  # The longer utilities come first, so `text-shadow-white` reads as a
  # shadow's colour, not as `text-` and `shadow-white`.
  # `from`, `via`, and `to` can match prose as well, as in "to-do" or
  # "from-scratch", which reads as a gradient stop's colour. That fails
  # safe: the check flags the word, and the prose is reworded.
  defp foreign_colour?(class) do
    case Regex.run(
           ~r/^(text-shadow|inset-shadow|drop-shadow|inset-ring|shadow|text|bg|border|outline|ring|decoration|accent|divide|fill|stroke|caret|placeholder|from|via|to)-(.+)$/,
           class
         ) do
      [_, utility, value] ->
        value = without_side(utility, value)

        value != "" and not String.ends_with?(value, "=") and
          not Regex.match?(~r/^\d+(\.\d+)?(px)?$/, value) and
          not Regex.match?(not_colours(utility), value) and
          not String.starts_with?(value, "bb-") and
          value not in ~w(transparent current inherit)

      nil ->
        false
    end
  end

  # Each colour utility's values that aren't colours. `text-decoration-*`
  # is a CSS property, as in `transition-[color,text-decoration-color]`.
  defp not_colours("text"),
    do:
      ~r/^(\d?xl|xs|sm|base|lg|left|center|right|justify|start|end|wrap|nowrap|balance|pretty|ellipsis|clip|decoration-.+)$/

  defp not_colours("bg"),
    do:
      ~r/^(cover|contain|auto|center|top|bottom|left|right|(left|right)-(top|bottom)|repeat(-.+)?|no-repeat|fixed|local|scroll|none|(clip|origin|blend|linear|radial|conic|gradient|size|position)(-.+)?)$/

  defp not_colours("border"),
    do: ~r/^(solid|dashed|dotted|double|hidden|none|collapse|separate|spacing(-.+)?)$/

  defp not_colours("outline"), do: ~r/^(none|hidden|solid|dashed|dotted|double|offset(-.+)?)$/
  defp not_colours("ring"), do: ~r/^inset$/

  defp not_colours("decoration"),
    do: ~r/^(solid|double|dotted|dashed|wavy|auto|from-font|clone|slice)$/

  defp not_colours("accent"), do: ~r/^auto$/
  defp not_colours("divide"), do: ~r/^(solid|dashed|dotted|double|none|(x|y)-reverse)$/
  defp not_colours(fill_or_stroke) when fill_or_stroke in ~w(fill stroke), do: ~r/^none$/
  defp not_colours("caret"), do: ~r/^auto$/

  defp not_colours(shadow) when shadow in ~w(shadow inset-shadow drop-shadow text-shadow),
    do: ~r/^(2xs|xs|sm|md|lg|xl|2xl|none|inner)$/

  # A gradient stop's position, as in `from-10%`.
  defp not_colours(stop) when stop in ~w(from via to), do: ~r/^\d+%$/

  # Every other value of an inset ring or a placeholder is a colour.
  defp not_colours(_utility), do: ~r/^$/

  # `border-t-2` is a width on a side, and `border-t-bb-rule` a colour on
  # one, so the side comes off before the value is read.
  defp without_side("border", value), do: String.replace(value, ~r/^[tblrxyse](-|$)/, "")
  defp without_side("divide", value), do: String.replace(value, ~r/^[xy](-|$)/, "")
  defp without_side("ring", value), do: String.replace(value, ~r/^offset(-|$)/, "")
  defp without_side(_utility, value), do: value

  # A typeface that isn't one of billboard's (`font-bb-…`): Tailwind's
  # `font-sans`, or a site's own `font-display`. A weight is a type
  # utility, which `type_utility?/1` reads.
  defp foreign_face?(class) do
    String.starts_with?(class, "font-") and not String.starts_with?(class, "font-bb-") and
      class not in @type_utilities
  end

  # The utilities that take a colour, with a side where one may have one.
  @colour_utility ~r/^(text-shadow|inset-shadow|drop-shadow|inset-ring|shadow|text|bg|border(-[tblrxyse])?|outline|ring(-offset)?|decoration|accent|divide(-[xy])?|fill|stroke|caret|placeholder|from|via|to)$/

  # CSS's named colours, which an arbitrary value may hold, as in
  # `bg-[white]`.
  @named_colours ~w(aliceblue antiquewhite aqua aquamarine azure beige bisque black
                    blanchedalmond blue blueviolet brown burlywood cadetblue chartreuse
                    chocolate coral cornflowerblue cornsilk crimson cyan darkblue darkcyan
                    darkgoldenrod darkgray darkgreen darkgrey darkkhaki darkmagenta
                    darkolivegreen darkorange darkorchid darkred darksalmon darkseagreen
                    darkslateblue darkslategray darkslategrey darkturquoise darkviolet deeppink
                    deepskyblue dimgray dimgrey dodgerblue firebrick floralwhite forestgreen
                    fuchsia gainsboro ghostwhite gold goldenrod gray green greenyellow grey
                    honeydew hotpink indianred indigo ivory khaki lavender lavenderblush
                    lawngreen lemonchiffon lightblue lightcoral lightcyan lightgoldenrodyellow
                    lightgray lightgreen lightgrey lightpink lightsalmon lightseagreen
                    lightskyblue lightslategray lightslategrey lightsteelblue lightyellow lime
                    limegreen linen magenta maroon mediumaquamarine mediumblue mediumorchid
                    mediumpurple mediumseagreen mediumslateblue mediumspringgreen
                    mediumturquoise mediumvioletred midnightblue mintcream mistyrose moccasin
                    navajowhite navy oldlace olive olivedrab orange orangered orchid
                    palegoldenrod palegreen paleturquoise palevioletred papayawhip peachpuff
                    peru pink plum powderblue purple rebeccapurple red rosybrown royalblue
                    saddlebrown salmon sandybrown seagreen seashell sienna silver skyblue
                    slateblue slategray slategrey snow springgreen steelblue tan teal thistle
                    tomato turquoise violet wheat white whitesmoke yellow yellowgreen)

  # The arbitrary values in `text` that hold a colour of their own: a
  # colour function (`rgb(…)`, `oklch(…)`, `color-mix(…)`), a `color:`
  # type hint, or, after a colour utility, a named colour. The splitter
  # breaks a value at its brackets and parentheses, so these are read
  # from the text whole. A hex is the splitter's (`stock_offence?/1`).
  defp arbitrary_colours(text), do: arbitrary_values(text) ++ arbitrary_properties(text)

  defp arbitrary_values(text) do
    for [class, utility, value] <- Regex.scan(~r/([a-z][a-z-]*)-\[([^\]\s"'`]+)\]/, text),
        colour_function?(value) or String.starts_with?(value, "color:") or
          (Regex.match?(@colour_utility, utility) and String.downcase(value) in @named_colours),
        do: class
  end

  # An arbitrary property, as in `[color:white]` or `hover:[fill:rgb(0_0_0)]`,
  # holds a colour of its own when its value has a colour function or, as
  # one of its words (`[border:1px_solid_red]`), a named colour, whatever
  # the property. It starts a word, or follows a variant's colon, so a
  # utility's arbitrary value (`text-[color:…]`) isn't read twice.
  defp arbitrary_properties(text) do
    for [class, _property, value] <-
          Regex.scan(~r/(?:^|[\s"'{:])(\[([a-z-]+):([^\]]+)\])/, text, capture: :all_but_first),
        colour_function?(value) or
          Enum.any?(String.split(value, "_"), &(String.downcase(&1) in @named_colours)),
        do: class
  end

  defp colour_function?(value),
    do: Regex.match?(~r/(?:rgba?|hsla?|hwb|lab|lch|oklab|oklch|color-mix|color)\(/i, value)

  # Each selector of each rule in `css`, the rules inside `@media` and
  # `@layer` blocks read as the others, and the blocks that hold no rule
  # of the page's dropped: the tokens (`:root`, `@theme`), the utilities
  # (`@utility`), and the animations (`@keyframes`).
  defp rule_selectors(css), do: css |> rules() |> Enum.flat_map(&elem(&1, 1))

  # The rules in `css`, as `{layers, selectors}`: the `@layer` blocks
  # each sits in, outermost first, and its selectors, each on one line.
  defp rules(css) do
    css
    |> String.replace(~r{/\*.*?\*/}s, "")
    |> rules([])
  end

  defp rules(css, layers) do
    css
    |> blocks("", [])
    |> Enum.flat_map(fn {prelude, body} ->
      cond do
        String.starts_with?(prelude, ["@media", "@supports"]) -> rules(body, layers)
        String.starts_with?(prelude, "@layer") -> rules(body, layers ++ [prelude])
        prelude == ":root" -> []
        String.starts_with?(prelude, ["@theme", "@utility", "@keyframes"]) -> []
        true -> [{layers, selectors(prelude)}]
      end
    end)
  end

  # The blocks at the top of `css`, as `{prelude, body}`. A statement
  # outside every block, such as an `@import`, ends at its `;`.
  defp blocks("", _prelude, blocks), do: Enum.reverse(blocks)
  defp blocks(";" <> rest, _prelude, blocks), do: blocks(rest, "", blocks)

  defp blocks("{" <> rest, prelude, blocks) do
    {body, rest} = body(rest, 0, "")
    blocks(rest, "", [{String.trim(prelude), body} | blocks])
  end

  defp blocks(<<char::utf8, rest::binary>>, prelude, blocks),
    do: blocks(rest, prelude <> <<char::utf8>>, blocks)

  defp body("", _depth, _body), do: flunk("editor.css has a block it doesn't close")
  defp body("}" <> rest, 0, body), do: {body, rest}
  defp body("}" <> rest, depth, body), do: body(rest, depth - 1, body <> "}")
  defp body("{" <> rest, depth, body), do: body(rest, depth + 1, body <> "{")

  defp body(<<char::utf8, rest::binary>>, depth, body),
    do: body(rest, depth, body <> <<char::utf8>>)

  # A selector list's selectors, split at its commas but not at those
  # inside `:is(…)` or `:has(…)`.
  defp selectors(prelude) do
    {selectors, last, 0} =
      for <<char::utf8 <- prelude>>, reduce: {[], "", 0} do
        {selectors, selector, 0} when char == ?, -> {[selector | selectors], "", 0}
        {selectors, selector, depth} when char == ?( -> {selectors, selector <> "(", depth + 1}
        {selectors, selector, depth} when char == ?) -> {selectors, selector <> ")", depth - 1}
        {selectors, selector, depth} -> {selectors, selector <> <<char::utf8>>, depth}
      end

    Enum.map(Enum.reverse([last | selectors]), &(&1 |> String.split() |> Enum.join(" ")))
  end

  defp foreign_vars(path, allowed) do
    ~r/var\(\s*--([\w-]+)/
    |> Regex.scan(File.read!(path), capture: :all_but_first)
    |> List.flatten()
    |> Enum.reject(&Regex.match?(allowed, &1))
    |> Enum.uniq()
  end
end
