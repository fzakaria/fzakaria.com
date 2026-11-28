# frozen_string_literal: true

# Tests for _plugins/svg_ids.rb, which gives the ids of an inline SVG a
# prefix so that two figures on one page do not define the same id.
#
# Each test passes a small SVG written by hand to SvgIds.namespace and
# compares the markup that comes back. Nothing is drawn and no tool runs.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/svg_ids_test.rb

require "minitest/autorun"
require_relative "../../_plugins/svg_ids"

class SvgIdsTest < Minitest::Test
  # The prefix every test asks for.
  PREFIX = "p1234abcd"

  # An id the SVG defines is given the prefix. Checked on a single element.
  def test_a_defined_id_gets_the_prefix
    svg = %(<svg><g id="axes_1"/></svg>)

    assert_equal %(<svg><g id="#{PREFIX}-axes_1"/></svg>), SvgIds.namespace(svg, PREFIX)
  end

  # A clip path and a marker are still found after the rename. Checked on an
  # SVG that refers to one id through url() and to another through href, in
  # the forms matplotlib and Graphviz write.
  def test_references_follow_the_id
    svg = <<~SVG
      <svg>
        <clipPath id="clip"><rect/></clipPath>
        <path id="marker"/>
        <g clip-path="url(#clip)"><use xlink:href="#marker"/></g>
      </svg>
    SVG

    namespaced = SvgIds.namespace(svg, PREFIX)

    assert_includes namespaced, %(clip-path="url(##{PREFIX}-clip)")
    assert_includes namespaced, %(xlink:href="##{PREFIX}-marker")
  end

  # A link to an id the SVG does not define points at the page around the
  # figure and is left alone. Checked on an anchor to a section of the post.
  def test_a_link_out_of_the_svg_is_left_alone
    svg = %(<svg><a href="#section"><text id="label">see</text></a></svg>)

    assert_includes SvgIds.namespace(svg, PREFIX), %(href="#section")
  end

  # An id that is the start of another id does not drag the longer one along.
  # Checked on two ids where one is a prefix of the other.
  def test_an_id_that_starts_another_id_is_renamed_alone
    svg = %(<svg><g id="node1"/><g id="node10"/><use href="#node10"/></svg>)

    namespaced = SvgIds.namespace(svg, PREFIX)

    assert_includes namespaced, %(id="#{PREFIX}-node10")
    assert_includes namespaced, %(href="##{PREFIX}-node10")
  end
end
