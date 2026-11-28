# frozen_string_literal: true

# Tests for the `excerpt_html` filter of _plugins/excerpt.rb, which turns a
# rendered excerpt into the short teaser on the index card.
#
# Each test renders a short piece of Markdown with kramdown, the way Jekyll
# does, runs the result through the filter and checks the markup that comes
# out.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/excerpt_test.rb

require "minitest/autorun"
require "jekyll"
require "kramdown"
require "kramdown-parser-gfm"
require_relative "../../_plugins/excerpt"

class ExcerptHtmlCommentsTest < Minitest::Test
  include Jekyll::ExcerptFilter

  # The opening delimiter of an HTML comment.
  COMMENT_OPEN = "<!--"

  # A teaser budget shorter than the comment in each test, so that a comment
  # which survives the filter is cut before its closing delimiter.
  SHORT_BUDGET = 40

  # The teaser for a piece of Markdown.
  def teaser(markdown, max_chars)
    excerpt_html(Kramdown::Document.new(markdown, input: "GFM").to_html, max_chars)
  end

  # A comment longer than the teaser budget is removed whole. Left in, the
  # truncation cuts the comment before its `-->`, and the browser then reads
  # the remainder of the index page as comment text. Checked by rendering a
  # post that opens with a multi-line comment and asserting that no comment
  # opener survives and that the paragraph after the comment is the teaser.
  def test_comment_longer_than_the_budget_is_dropped
    html = teaser(<<~MD, SHORT_BUDGET)
      <!--
        DRAFT NOTES
        - Every number inside <mark>...</mark> is provisional.
        - Alternate titles: "one", "two", "three".
      -->

      The first sentence.
    MD

    refute_includes html, COMMENT_OPEN
    assert_equal "The first sentence.", html
  end

  # A comment in the middle of a sentence is removed without taking the text
  # on either side. Checked by rendering a paragraph with an inline comment
  # and asserting on the words around the comment.
  def test_inline_comment_keeps_the_surrounding_text
    html = teaser("Before <!-- an aside --> after.", SHORT_BUDGET)

    refute_includes html, COMMENT_OPEN
    assert_equal "Before after.", html
  end
end
