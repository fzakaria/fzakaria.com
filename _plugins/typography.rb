# frozen_string_literal: true

# Build-time typography passes over the rendered HTML.
#
# Everything here exists so that the browser does no work at runtime — the site
# ships zero JavaScript, so anything that would normally need a script has to
# happen once, here, at build time.
#
#   1. Footnotes are lifted out of the endnote list and planted after the
#      block that references them, so the stylesheet can set them in the right
#      margin as sidenotes. The margin layout comes from Tufte CSS:
#      https://edwardtufte.github.io/tufte-css/#sidenotes
#      The markup differs. Tufte CSS writes the note inside the sentence,
#      which breaks text selection, reader modes and text browsers, and on a
#      phone cuts the sentence in two. Kana's critique lays this out and
#      proposes the sibling block used here:
#      https://kyo.iroiro.party/en/posts/why-not-tufte-css/
#   2. Rouge's `language-foo` wrapper gets a `data-lang` attribute so the
#      stylesheet can print the language on the code block.
#   3. Tables are wrapped in a scroll container so a wide table scrolls itself
#      instead of the whole page.
#   4. A code block followed by `{: data-mark="2,5-7"}` gets those lines,
#      counted from 1, wrapped in <mark class="line">, so a post can point at
#      the lines that matter in a long listing.
module Typography
  # <div class="footnotes" role="doc-endnotes"><ol> ... </ol></div>
  FOOTNOTES = %r{<div class="footnotes"[^>]*>\s*<ol>(.*?)</ol>\s*</div>}m

  # <li id="fn:1"> ... </li>, split apart rather than matched greedily so that
  # a footnote containing its own list still comes out whole.
  NOTE = %r{\A<li id="fn:([^"]+)"[^>]*>(.*)</li>\s*\z}m

  # The "↩" backlink kramdown appends; pointless once the note is in the margin.
  BACKLINK = %r{\s*<a href="\#fnref:[^"]*"[^>]*class="reversefootnote"[^>]*>.*?</a>}m

  # <sup id="fnref:1"><a href="#fn:1" ...>1</a></sup>
  REF = %r{<sup id="fnref:([^"]+?)(?::\d+)?"[^>]*>\s*<a href="\#fn:[^"]*"[^>]*>(.*?)</a>\s*</sup>}m

  # The paragraph kramdown leaves behind when a note ends in a block: the
  # backlink sat in a paragraph of its own, and BACKLINK has just emptied it.
  EMPTY_PARAGRAPH = %r{\s*<p>\s*</p>}

  # The opening tag of a note body's first paragraph, where the note's number
  # is written.
  FIRST_PARAGRAPH = /\A<p(?:\s[^>]*)?>/

  # The opening tag of an author-written margin note: any element kramdown
  # gave the `aside` class from a `{: .aside}` after the block.
  ASIDE = /<[a-z][a-z0-9]*\b[^>]*\bclass="(?:[^"]*\s)?aside(?:\s[^"]*)?"[^>]*>/

  # One comment or one tag, with the slash of a closing tag and the tag's name
  # captured. Quoted attribute values are skipped whole, so a `>` inside one
  # does not end the tag early.
  TAG = %r{<!--.*?-->|<(/?)([A-Za-z][A-Za-z0-9-]*)(?:[^>"']|"[^"]*"|'[^']*')*>}m

  # Elements that never have a closing tag.
  VOID_ELEMENTS = %w[area base br col embed hr img input link meta source track wbr].freeze

  # Elements whose content is text even where it looks like markup.
  RAW_TEXT_ELEMENTS = %w[script style].freeze

  # A note is planted after the innermost of these that holds its reference.
  NOTE_HOSTS = %w[p h1 h2 h3 h4 h5 h6 dt summary figcaption].freeze

  # A note referenced inside one of these is planted after the outermost one
  # instead. A list item is a positioned box, for its marker, and a note
  # inside a positioned box cannot be stacked against the notes outside it; a
  # note inside a table would become part of the table's own layout. A note
  # inside a blockquote would be drawn within the quote's rule on a phone, as
  # though the note were part of the words quoted.
  NOTE_HOISTS = %w[ul ol dl table blockquote].freeze

  # The walk outwards from a reference ends at the first of these.
  PAGE_ROOTS = %w[article main body].freeze

  # CSS anchor names, each suffixed with a margin note's place in the page.
  # ANCHOR names the spot a note is pinned beside, NOTE names the note's own
  # box so that the next note can stay clear of it. _sass/style.scss reads
  # them through the --sn-anchor and --sn-prev properties written below.
  ANCHOR_NAME = "--sn-anchor-"
  NOTE_NAME = "--sn-note-"

  # What separates a note's number from the first word of its body.
  NUMBER_GAP = "&nbsp;"

  # One change to the page: the text from `start` up to `finish` gives way to
  # `text`. An insertion has `start == finish`.
  Edit = Struct.new(:start, :finish, :text)

  # A closing tag that ends an element opened before a scan began.
  Closer = Struct.new(:name, :start, :finish)

  # Something bound for the margin, at the place the page mentions it: the
  # first reference to a note, a later reference to the same note, or the
  # opening tag of an author-written aside. `id` and `label` are a note's
  # kramdown id and printed number, and are nil for an aside.
  MarginItem = Struct.new(:kind, :start, :finish, :id, :label)

  # Kramdown already gives every heading an id; this turns the § that hangs in
  # the gutter into a link to it, so a section can be cited directly.
  HEADING = %r{<(h[1-3]) id="([^"]+)">}

  CODE_BLOCK = %r{<div class="language-([A-Za-z0-9_+#-]+) highlighter-rouge">}

  # Languages where a label would be noise rather than information.
  UNLABELLED = %w[text plaintext plain console output].freeze

  # A code block kramdown gave the `data-mark` attribute of an IAL after it:
  # the lines to mark, the wrapper's classes, then its code.
  MARKED_BLOCK = %r{<div data-mark="([0-9, -]+)" class="([^"]+)">(.*?<code>)(.*?)(</code>)}m

  # Rouge's markup: the only tags inside a highlighted block.
  SPAN_TAG = %r{<span[^>]*>|</span>}

  module_function

  # The margin pass writes a style attribute onto whichever block follows an
  # aside, so it runs after the passes that match a heading or a code block's
  # wrapper by its exact opening tag. It runs before the table pass so that a
  # note referenced in a table lands outside the table's scroll wrapper.
  def apply(html)
    html = heading_anchors(html)
    html = mark_lines(html)
    html = code_labels(html)
    html = sidenotes(html)
    scrollable_tables(html)
  end

  def heading_anchors(html)
    html.gsub(HEADING) do
      tag = Regexp.last_match(1)
      id = Regexp.last_match(2)

      %(<#{tag} id="#{id}">) +
        %(<a class="hanchor" href="##{id}" aria-label="Permalink to this section">§</a>)
    end
  end

  # Plant each footnote after the block that references it, and chain every
  # margin note, footnote or `{: .aside}`, to the one before it.
  #
  # The footnotes are all-or-nothing on purpose: if any note cannot be paired
  # with a reference, or has no block to follow, the page keeps kramdown's
  # endnote list as it was rather than showing some notes twice. The asides on
  # such a page are still chained.
  def sidenotes(html)
    page, notes = lift_endnotes(html)

    typeset_margin(page, notes) || typeset_margin(html, {})
  end

  # The page with kramdown's endnote list cut out, and the notes that were in
  # the list keyed by id. A page with no list comes back whole, with no notes.
  def lift_endnotes(html)
    match = html.match(FOOTNOTES)
    return [html, {}] if match.nil?

    notes = parse_notes(match[1])
    return [html, {}] if notes.empty?

    [html.sub(FOOTNOTES, ""), notes]
  end

  def parse_notes(list)
    notes = {}

    list.split(/(?=<li id="fn:)/).each do |chunk|
      chunk = chunk.strip
      next if chunk.empty?

      m = chunk.match(NOTE)
      next if m.nil?

      notes[m[1]] = m[2].gsub(BACKLINK, "").gsub(EMPTY_PARAGRAPH, "").strip
    end

    notes
  end

  # The page with every margin item written out, or nil if a note found no
  # block to follow or was never referenced.
  def typeset_margin(page, notes)
    edits = []
    pinned = {}
    chain = 0
    planted = 0

    margin_items(page, notes).each do |item|
      # A later reference to a note already planted: a marker and nothing else.
      if item.kind == :repeat
        edits << Edit.new(item.start, item.finish, marker(item, nil))
        next
      end

      chain += 1

      # An aside stays where the author wrote it and is pinned to the block
      # after it.
      if item.kind == :aside
        target = aside_target(page, item.finish)
        anchor = target && (pinned[target.begin(0)] ||= pin(edits, target, chain))
        tag = page[item.start...item.finish]
        edits << Edit.new(item.start, item.finish, with_style(tag, chain_style(anchor, chain)))
        next
      end

      # A footnote: its reference becomes a marker carrying the anchor, and
      # its body is planted after the block holding the reference.
      position = note_position(page, item.finish)
      return nil if position.nil?

      anchor = "#{ANCHOR_NAME}#{chain}"
      edits << Edit.new(item.start, item.finish, marker(item, anchor))
      edits << Edit.new(position, position, note(item, notes[item.id], chain_style(anchor, chain)))
      planted += 1
    end

    # A note nothing referenced was never planted, and would be lost.
    return nil unless planted == notes.size

    splice(page, edits)
  end

  # Every footnote reference and every aside on the page, in page order. That
  # order is the order the margin stacks them in.
  def margin_items(page, notes)
    seen = {}
    items = []

    page.to_enum(:scan, REF).each do
      match = Regexp.last_match
      id = match[1]

      # A reference to a note the endnote list does not hold is left alone.
      next unless notes.key?(id)

      kind = seen.key?(id) ? :repeat : :note
      seen[id] = true
      items << MarginItem.new(kind, match.begin(0), match.end(0), id, match[2])
    end

    page.to_enum(:scan, ASIDE).each do
      match = Regexp.last_match
      items << MarginItem.new(:aside, match.begin(0), match.end(0), nil, nil)
    end

    items.sort_by(&:start)
  end

  # Where a note belongs, given the offset just past its reference: after the
  # outermost list, table or blockquote holding the reference, or failing one,
  # after the innermost paragraph or heading. Nil if the reference is in
  # neither.
  def note_position(page, from)
    host = nil
    hoist = nil

    each_enclosing_closer(page, from) do |closer|
      break if PAGE_ROOTS.include?(closer.name)

      hoist = closer if NOTE_HOISTS.include?(closer.name)
      host ||= closer if NOTE_HOSTS.include?(closer.name)
    end

    (hoist || host)&.finish
  end

  # The opening tag of the block an aside is pinned to: the first element
  # after the aside that is not an aside itself, since one margin note cannot
  # be pinned to another. Nil if nothing follows the aside inside its parent.
  def aside_target(page, from)
    cursor = from

    loop do
      # Step over the aside the cursor is inside, to the tag after it.
      own = nil
      each_enclosing_closer(page, cursor) do |closer|
        own = closer
        break
      end
      return nil if own.nil?

      following = next_tag(page, own.finish)
      return nil if following.nil? || following[1] == "/"
      return following unless following[0].match?(/\A#{ASIDE}\z/o)

      cursor = following.end(0)
    end
  end

  # Give the block an aside is pinned to its anchor name, and return the name.
  def pin(edits, target, chain)
    anchor = "#{ANCHOR_NAME}#{chain}"
    edits << Edit.new(target.begin(0), target.end(0), with_style(target[0], "anchor-name: #{anchor}"))
    anchor
  end

  # Yield, innermost first, the closing tag of every element that was already
  # open at `from`.
  def each_enclosing_closer(page, from)
    depth = 0
    cursor = from

    while (tag = next_tag(page, cursor))
      cursor = tag.end(0)
      name = tag[2].downcase

      # A closing tag either ends an element opened during the scan, or one
      # opened before the scan began, which is the kind being looked for.
      if tag[1] == "/"
        if depth.zero?
          yield Closer.new(name, tag.begin(0), tag.end(0))
        else
          depth -= 1
        end
        next
      end

      next if VOID_ELEMENTS.include?(name) || tag[0].end_with?("/>")

      # A stylesheet or a script is skipped whole: a `<` in one is not a tag.
      if RAW_TEXT_ELEMENTS.include?(name)
        close = page.match(%r{</#{name}\s*>}i, cursor)
        return if close.nil?

        cursor = close.end(0)
        next
      end

      depth += 1
    end
  end

  # The first tag at or after `from`, passing over comments.
  def next_tag(page, from)
    cursor = from

    while (tag = TAG.match(page, cursor))
      return tag unless tag[2].nil?

      cursor = tag.end(0)
    end

    nil
  end

  # The superscript left in the text where a note is referenced. It links to
  # the note, and the first reference to a note carries the anchor the note
  # is pinned beside.
  def marker(item, anchor)
    attributes = %(class="sn-ref")
    attributes += %( id="fnref:#{item.id}" style="anchor-name: #{anchor}") if anchor

    %(<sup #{attributes}><a href="#fn:#{item.id}" role="doc-noteref">#{item.label}</a></sup>)
  end

  # A note as a block of its own. Its number links back to the reference and
  # leads the first paragraph of the body, or stands alone above a body that
  # opens with something else, such as a listing.
  #
  # The number is joined to the body's first word by a no-break space. A line
  # may break at an ordinary space, and a note that is nothing but a long URL
  # took that break, which left the number alone on a line above the URL.
  def note(item, body, style)
    number = %(<a class="sn-num" href="#fnref:#{item.id}" role="doc-backlink">#{item.label}</a>)
    numbered = body.sub(FIRST_PARAGRAPH) { |open| "#{open}#{number}#{NUMBER_GAP}" }
    numbered = "<p>#{number}</p>#{body}" if numbered == body

    %(<aside class="sidenote" id="fn:#{item.id}" role="doc-footnote" style="#{style}">#{numbered}</aside>)
  end

  # The declarations that place one margin note in the chain: the anchor the
  # note is pinned beside, the name of the note's own box, and the box of the
  # note before it.
  def chain_style(anchor, chain)
    declarations = []
    declarations << "--sn-anchor: #{anchor}" if anchor
    declarations << "anchor-name: #{NOTE_NAME}#{chain}"
    declarations << "--sn-prev: #{NOTE_NAME}#{chain - 1}" if chain > 1
    declarations.join("; ")
  end

  # An opening tag with the declarations added to its style attribute, ahead
  # of any the tag already carries.
  def with_style(tag, declarations)
    return tag.sub(/\sstyle="/) { |open| "#{open}#{declarations}; " } if tag.match?(/\sstyle="/)

    tag.sub(%r{\s*/?>\z}) { |close| %( style="#{declarations}"#{close}) }
  end

  # The page with every edit applied. Edits are taken in page order, and an
  # insertion goes ahead of a replacement that starts at the same offset.
  def splice(page, edits)
    out = +""
    cursor = 0

    ordered = edits.each_with_index.sort_by do |edit, index|
      [edit.start, edit.start == edit.finish ? 0 : 1, index]
    end

    ordered.each do |edit, _index|
      out << page[cursor...edit.start] << edit.text
      cursor = edit.finish
    end

    out << page[cursor..]
  end

  # Wrap each marked line of a code block in <mark class="line">, and drop
  # the attribute so the wrapper looks like any other code block.
  def mark_lines(html)
    html.gsub(MARKED_BLOCK) do
      marks = line_numbers(Regexp.last_match(1))
      wrapper = Regexp.last_match(2)
      head = Regexp.last_match(3)
      code = Regexp.last_match(4)
      tail = Regexp.last_match(5)
      %(<div class="#{wrapper}">#{head}#{marked(code, marks)}#{tail})
    end
  end

  # "2,5-7" as the line numbers [2, 5, 6, 7].
  def line_numbers(spec)
    spec.split(",").flat_map do |part|
      first, last = part.strip.split("-", 2).map(&:to_i)
      (first..(last || first)).to_a
    end
  end

  # The code's lines with the marked ones wrapped. Rouge lets a span run
  # across lines, so each line reopens the spans open at its start and
  # closes those still open at its end, which keeps a wrapped line's markup
  # whole. A mark is a block and ends its line itself, so it drops the
  # newline.
  def marked(code, marks)
    open = []
    lines = code.split("\n", -1)
    lines.each_with_index.map do |line, i|
      reopened = open.join
      line.scan(SPAN_TAG) { |tag| tag.start_with?("</") ? open.pop : open.push(tag) }
      whole = reopened + line + ("</span>" * open.size)
      next %(<mark class="line">#{whole}</mark>) if marks.include?(i + 1)
      next whole if i == lines.size - 1

      "#{whole}\n"
    end.join
  end

  def code_labels(html)
    html.gsub(CODE_BLOCK) do
      lang = Regexp.last_match(1)
      next Regexp.last_match(0) if UNLABELLED.include?(lang.downcase)

      %(<div class="language-#{lang} highlighter-rouge" data-lang="#{lang}">)
    end
  end

  def scrollable_tables(html)
    return html unless html.include?("<table")

    html
      .gsub(/<table(\s[^>]*)?>/) { %(<div class="table-scroll"><table#{Regexp.last_match(1)}>) }
      .gsub("</table>", "</table></div>")
  end
end

# Strips footnote machinery out of a rendered fragment.
#
# An excerpt is rendered on its own, so kramdown numbers its footnotes from
# scratch and appends the whole endnote list to it. `Typography.apply` never
# sees that fragment — the `post_render` hook below only fires for documents
# and pages — so the index page would otherwise print the citations as part of
# the teaser. This filter drops both the endnote list and the superscript
# markers that point at it, leaving just the prose.
module Jekyll
  module FootnoteFilter
    def strip_footnotes(input)
      return input if input.nil?

      input.to_s.gsub(Typography::FOOTNOTES, "").gsub(Typography::REF, "")
    end
  end
end

Liquid::Template.register_filter(Jekyll::FootnoteFilter)

Jekyll::Hooks.register %i[documents pages], :post_render do |doc|
  next unless doc.output_ext == ".html"

  doc.output = Typography.apply(doc.output)
end
