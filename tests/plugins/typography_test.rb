# frozen_string_literal: true

# Tests for the sidenote pass of _plugins/typography.rb, which lifts kramdown's
# endnotes out of the list at the foot of the page and plants each one after
# the block that references it.
#
# Each test renders a short piece of Markdown with kramdown, the way Jekyll
# does, runs the result through Typography.apply and checks the markup that
# comes out. Going through kramdown rather than hand-written HTML keeps the
# tests honest about what the plugin is really handed.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/typography_test.rb

require "minitest/autorun"
require "jekyll"
require "kramdown"
require "kramdown-parser-gfm"
require_relative "../../_plugins/typography"

class TypographySidenotesTest < Minitest::Test
  # A note's opening tag, up to and including its `>`.
  NOTE_OPEN = /<aside class="sidenote"[^>]*>/

  # The typeset page for a piece of Markdown.
  def render(markdown)
    Typography.apply(Kramdown::Document.new(markdown, input: "GFM").to_html)
  end

  # The value of one CSS declaration inside a tag's style attribute.
  def declaration(tag, property)
    style = tag[/\sstyle="([^"]*)"/, 1].to_s
    style[/(?:\A|;\s*)#{Regexp.escape(property)}:\s*([^;]+)/, 1]
  end

  # The opening tags of every note on the page, in document order.
  def notes(html)
    html.scan(NOTE_OPEN)
  end

  # A reference in the middle of a sentence leaves the sentence whole: the
  # paragraph holds only the marker, and the note is the next sibling. Checked
  # by matching the paragraph from its first word to its last around the
  # marker, then the note straight after its closing tag.
  def test_note_follows_the_paragraph_that_references_it
    html = render(<<~MD)
      Before,[^n] and after.

      [^n]: The body of the note.
    MD

    assert_match(
      %r{<p>Before,<sup class="sn-ref"[^>]*>.*?</sup> and after\.</p>\s*<aside class="sidenote"[^>]*>.*The body of the note\.}m,
      html
    )
    refute_match(/class="footnotes"/, html)
  end

  # Two references in one paragraph put both notes after the paragraph, in the
  # order they were referenced. Checked by the order of the two bodies.
  def test_notes_of_one_paragraph_keep_their_order
    html = render(<<~MD)
      One[^a] and two.[^b]

      [^a]: First body.
      [^b]: Second body.
    MD

    assert_match(%r{and two\.<sup.*?</sup></p>\s*<aside.*First body\..*</aside>\s*<aside.*Second body\.}m, html)
  end

  # The marker links to its note and the note's number links back, using the
  # ids kramdown gives an endnote. Checked on the four attributes involved.
  def test_reference_and_note_link_to_each_other
    html = render(<<~MD)
      Text.[^n]

      [^n]: Body.
    MD

    assert_match(%r{<sup class="sn-ref" id="fnref:n"[^>]*><a href="#fn:n" role="doc-noteref">1</a></sup>}, html)
    assert_match(/<aside class="sidenote" id="fn:n" role="doc-footnote"/, html)
    assert_match(%r{<a class="sn-num" href="#fnref:n" role="doc-backlink">1</a>}, html)
  end

  # The note's number is joined to the first word of the body by a no-break
  # space. With an ordinary space, a note that is nothing but a long URL broke
  # at that space and left the number alone on a line above the URL. Checked
  # by the entity sitting between the number and the first word.
  def test_number_is_bound_to_the_first_word
    html = render(<<~MD)
      Text.[^n]

      [^n]: Body.
    MD

    assert_match(%r{role="doc-backlink">1</a>&nbsp;Body\.}, html)
  end

  # A note referenced twice is planted once, after the first reference; the
  # second reference is a marker only. Checked by counting notes and markers.
  def test_repeated_reference_plants_one_note
    html = render(<<~MD)
      First.[^n]

      Second.[^n]

      [^n]: Body.
    MD

    assert_equal 1, notes(html).size
    assert_equal 2, html.scan(/<sup class="sn-ref"/).size
    assert_match(%r{First\.<sup.*?</sup></p>\s*<aside}m, html)
  end

  # A note referenced inside a list is planted after the whole list, because a
  # list item is a positioned box and a note inside one cannot be stacked
  # against the notes outside it. Checked for a tight and a loose list by the
  # note following the list's closing tag and not appearing inside the list.
  def test_note_in_a_list_follows_the_list
    tight = render(<<~MD)
      - item one[^n]
      - item two

      [^n]: Body.
    MD
    loose = render(<<~MD)
      1. item one[^n]

      2. item two

      [^n]: Body.
    MD

    assert_match(%r{</ul>\s*<aside class="sidenote"}, tight)
    refute_match(%r{<aside.*</ul>}m, tight)
    assert_match(%r{</ol>\s*<aside class="sidenote"}, loose)
    refute_match(%r{<aside.*</ol>}m, loose)
  end

  # A note referenced inside a table is planted after the table, and outside
  # the wrapper that lets a wide table scroll. Checked by the note following
  # the wrapper's closing tag.
  def test_note_in_a_table_follows_the_table
    html = render(<<~MD)
      | A | B |
      |---|---|
      | cell[^n] | x |

      [^n]: Body.
    MD

    assert_match(%r{</table></div>\s*<aside class="sidenote"}, html)
  end

  # A note referenced inside a blockquote is planted after the quote, since
  # the note is the author's and not part of the words quoted. Checked by the
  # note following the quote's closing tag and not appearing inside the quote.
  def test_note_in_a_blockquote_follows_the_quote
    html = render(<<~MD)
      > quoted[^n]

      [^n]: Body.
    MD

    assert_match(%r{</blockquote>\s*<aside class="sidenote"}, html)
    refute_match(%r{<aside.*</blockquote>}m, html)
  end

  # A note referenced in a heading is planted after the heading. Checked by
  # the note following the heading's closing tag.
  def test_note_in_a_heading_follows_the_heading
    html = render(<<~MD)
      ## Title[^n]

      [^n]: Body.
    MD

    assert_match(%r{</h2>\s*<aside class="sidenote"}, html)
  end

  # A note may hold block content such as a code block, which the old inline
  # <span> could not. Checked by the listing surviving inside the note, with
  # no endnote list left over and no empty paragraph where kramdown's
  # backlink used to be.
  def test_note_may_hold_a_code_block
    html = render(<<~MD)
      Text.[^n]

      [^n]: Run this:

          ```sh
          ls
          ```
    MD

    assert_match(%r{<aside class="sidenote".*<pre.*</pre>.*</aside>}m, html)
    refute_match(/class="footnotes"/, html)
    refute_match(%r{<p>\s*</p>}, html)
  end

  # Each note names the anchor on its own reference and the note before it, so
  # the stylesheet can pin a note beside its reference and push it below the
  # previous note. Checked on the style of the reference and of both notes.
  def test_notes_are_chained_in_document_order
    html = render(<<~MD)
      One.[^a]

      Two.[^b]

      [^a]: First body.
      [^b]: Second body.
    MD

    first, second = notes(html)
    references = html.scan(/<sup class="sn-ref"[^>]*>/)

    assert_equal "--sn-anchor-1", declaration(references[0], "anchor-name")
    assert_equal "--sn-anchor-1", declaration(first, "--sn-anchor")
    assert_equal "--sn-note-1", declaration(first, "anchor-name")
    assert_nil declaration(first, "--sn-prev")

    assert_equal "--sn-anchor-2", declaration(references[1], "anchor-name")
    assert_equal "--sn-anchor-2", declaration(second, "--sn-anchor")
    assert_equal "--sn-note-1", declaration(second, "--sn-prev")
  end

  # An author-written `{: .aside}` joins the same chain: the aside is pinned
  # to the block that follows it, and a later note stacks below the aside.
  # Checked on the style of the aside, of the following paragraph and of the
  # note.
  def test_aside_joins_the_chain
    html = render(<<~MD)
      {: .aside}
      An aside.

      A paragraph with a note.[^n]

      [^n]: Body.
    MD

    aside = html[/<p class="aside"[^>]*>/]
    paragraph = html[%r{</p>\s*(<p[^>]*>)A paragraph}, 1]
    note = notes(html).first

    assert_equal "--sn-anchor-1", declaration(aside, "--sn-anchor")
    assert_equal "--sn-note-1", declaration(aside, "anchor-name")
    assert_equal "--sn-anchor-1", declaration(paragraph, "anchor-name")
    assert_equal "--sn-anchor-2", declaration(note, "--sn-anchor")
    assert_equal "--sn-note-1", declaration(note, "--sn-prev")
  end

  # Two asides in a row are both pinned to the first block after them, since
  # an aside cannot be pinned to another aside. Checked by both naming the
  # anchor on the paragraph and the second naming the first as its
  # predecessor.
  def test_consecutive_asides_share_the_block_after_them
    html = render(<<~MD)
      {: .aside}
      First aside.

      {: .aside}
      Second aside.

      The paragraph.
    MD

    first, second = html.scan(/<p class="aside"[^>]*>/)
    paragraph = html[/(<p[^>]*>)The paragraph/, 1]

    assert_equal "--sn-anchor-1", declaration(paragraph, "anchor-name")
    assert_equal "--sn-anchor-1", declaration(first, "--sn-anchor")
    assert_equal "--sn-anchor-1", declaration(second, "--sn-anchor")
    assert_equal "--sn-note-1", declaration(second, "--sn-prev")
  end

  # An aside ahead of a code block must not cost the block its language
  # label: the anchor is written onto the block's wrapper, and the label pass
  # matches that wrapper too. Checked by both attributes being on the wrapper.
  def test_aside_before_a_code_block_keeps_the_language_label
    html = render(<<~MD)
      {: .aside}
      An aside.

      ```c
      int x;
      ```
    MD

    wrapper = html[/<div class="language-c highlighter-rouge"[^>]*>/]

    assert_match(/data-lang="c"/, wrapper)
    assert_equal "--sn-anchor-1", declaration(wrapper, "anchor-name")
  end

  # A page with no notes and no asides is left exactly as kramdown wrote it.
  def test_page_without_notes_is_untouched
    html = Kramdown::Document.new("Just a paragraph.\n", input: "GFM").to_html

    assert_equal html, Typography.apply(html)
  end

  # If a note cannot be paired with a reference the page keeps kramdown's
  # endnote list as it was, so that no note is shown twice or lost. Checked
  # with an endnote list whose note nothing in the text points at.
  def test_unpaired_note_keeps_the_endnote_list
    html = <<~HTML
      <p>No reference here.</p>
      <div class="footnotes" role="doc-endnotes">
        <ol>
          <li id="fn:orphan">
            <p>Orphan. <a href="#fnref:orphan" class="reversefootnote" role="doc-backlink">&#8617;</a></p>
          </li>
        </ol>
      </div>
    HTML

    assert_equal html, Typography.apply(html)
  end
end
