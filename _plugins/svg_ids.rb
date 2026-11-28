# frozen_string_literal: true

require "set"

# Gives the ids of one inline SVG a prefix of its own.
#
# The tools that draw the figures name their elements for a file that holds
# one figure. Graphviz counts from scratch in every file -- graph0, node1,
# edge1 -- and matplotlib does the same for its groups -- axes_1, text_3 --
# and names every clip path and marker by a hash of its content, so two
# charts with the same panel get the same clip path id. All of that is fine
# for a file and wrong once two figures share a page: duplicate ids are
# invalid HTML, and url(#clip) then means the clip path of whichever figure
# the browser reached first.
#
# graphviz.rb and plotnine.rb both call SvgIds.namespace on read, with a
# prefix taken from the cache key of the figure.
module SvgIds
  # An id the SVG defines.
  DEFINITION = /\bid="([^"]+)"/.freeze

  # The two ways an SVG refers back to an id: url(#x) for a clip path or a
  # fill, and href for a marker or a link into the same document. The second
  # also matches xlink:href, which is the spelling matplotlib writes.
  PAINT = /url\(#([^)]+)\)/.freeze
  LINK = /href="#([^"]+)"/.freeze

  # The SVG with `prefix-` in front of every id it defines and of every
  # reference to one of those ids.
  #
  # Only ids the SVG defines are renamed. An author's URL="#section" on a
  # Graphviz node is a link to the page around the figure and has to keep
  # pointing there.
  def self.namespace(svg, prefix)
    defined = svg.scan(DEFINITION).flatten.to_set
    renamed = ->(id) { defined.include?(id) ? "#{prefix}-#{id}" : id }

    svg
      .gsub(DEFINITION) { %(id="#{renamed.call(Regexp.last_match(1))}") }
      .gsub(PAINT) { "url(##{renamed.call(Regexp.last_match(1))})" }
      .gsub(LINK) { %(href="##{renamed.call(Regexp.last_match(1))}") }
  end
end
