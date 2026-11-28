# frozen_string_literal: true

# Tests for the header reader of _plugins/images.rb, which decides what the
# plugin knows about an image without starting ImageMagick.
#
# Each test writes the first bytes of a WebP file into a temporary directory
# and asks Images::Dimensions about the file. The files are headers only: no
# pixel data follows, and nothing here decodes an image.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/images_test.rb

require "minitest/autorun"
require "jekyll"
require "tmpdir"
require_relative "../../_plugins/images"

class ImagesAnimatedWebpTest < Minitest::Test
  # The size of the canvas every header below declares.
  WIDTH = 1310
  HEIGHT = 806

  # The flag bits of a VP8X chunk that the tests set: a file with an alpha
  # channel, and a file with animation frames.
  ALPHA_FLAG = 0x10
  ANIMATION_FLAG = 0x02

  def setup
    @root = Dir.mktmpdir("images-test")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  # A little-endian 24-bit integer, the width of the fields of a VP8X chunk.
  def le24(value)
    [value].pack("V")[0, 3]
  end

  # The path of a WebP file that is an extended-format header with the given
  # flags and nothing after it.
  def extended_webp(flags)
    chunk = [flags].pack("C") + ("\0" * 3) + le24(WIDTH - 1) + le24(HEIGHT - 1)
    body = "WEBP".b + "VP8X".b + [chunk.bytesize].pack("V") + chunk
    path = File.join(@root, "image.webp")
    File.binwrite(path, "RIFF".b + [body.bytesize].pack("V") + body)
    path
  end

  # A WebP whose header sets the animation flag is reported as animated, so
  # that the plugin serves the file as it is: a resize would have to redraw
  # every frame, and ImageMagick fails on the attempt. Checked on a header
  # with the flag set beside the alpha flag.
  def test_a_webp_with_the_animation_flag_is_animated
    path = extended_webp(ANIMATION_FLAG | ALPHA_FLAG)

    assert Images::Dimensions.animated?(path)
    assert_equal [WIDTH, HEIGHT], Images::Dimensions.of(path)
  end

  # A still WebP in the same extended format is not animated. Checked on a
  # header that sets only the alpha flag.
  def test_a_still_webp_is_not_animated
    refute Images::Dimensions.animated?(extended_webp(ALPHA_FLAG))
  end

  # A file that is not a WebP at all is not animated, and neither is a path
  # with no file behind it. Checked on a PNG signature and a missing path.
  def test_other_files_are_not_animated
    png = File.join(@root, "image.png")
    File.binwrite(png, "\x89PNG\r\n\x1a\n".b + ("\0" * 32))

    refute Images::Dimensions.animated?(png)
    refute Images::Dimensions.animated?(File.join(@root, "missing.webp"))
  end
end
