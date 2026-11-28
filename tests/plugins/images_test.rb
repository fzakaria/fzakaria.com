# frozen_string_literal: true

# Tests for _plugins/images.rb.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/images_test.rb

require "minitest/autorun"
require "jekyll"
require "tmpdir"
require_relative "../../_plugins/images"

# Tests for the header reader of _plugins/images.rb, which decides what the
# plugin knows about an image without starting ImageMagick.
#
# Each test writes the first bytes of a WebP file into a temporary directory
# and asks Images::Dimensions about the file. The files are headers only: no
# pixel data follows, and nothing here decodes an image.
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

# Lets a test run a block at the start of every `resize` the plugin makes.
# Prepended to the plugin once; the block is nil outside the test that sets
# one, and `resize` is then the plugin's own.
module ResizeProbe
  class << self
    attr_accessor :on_resize
  end

  def resize(source, target, width, ext)
    ResizeProbe.on_resize&.call(source, width)
    super
  end
end

Images.singleton_class.prepend(ResizeProbe)

# Tests for the derivatives _plugins/images.rb builds for one image: the
# down-scaled copies and their WebP tier, at each width of the ladder.
#
# Each test builds a temporary site out of plain structs: a stylesheet that
# publishes the layout, one page with one <img>, and one source image drawn
# by ImageMagick. The plugin then runs for real, so these tests start
# `magick` and need the tools of `nix develop`.
class ImagesDerivativesTest < Minitest::Test
  # The parts of a Jekyll site and of a page that the plugin reads.
  Site = Struct.new(:source, :pages, :documents, :static_files)
  Page = Struct.new(:url, :output, :output_ext)

  # A layout whose column is 702px, the same numbers the real stylesheet
  # publishes, so the ladder is 702px and 1404px.
  STYLESHEET = ":root{--measure:36rem;--root-max:19.5px;--layout-breakpoint:67.5625rem}"
  LADDER = [702, 1404].freeze

  # The source image: wider than the top of the ladder, so both widths are
  # built. Plasma with a fixed seed is the same picture on every run, and is
  # busy enough that a down-scaled PNG is smaller than the original.
  SOURCE_NAME = "wide.png"
  SOURCE_GEOMETRY = "2000x300"
  SOURCE_SEED = "1"

  # How long one `resize` waits for the `resize` of the other width before
  # the test gives up on the two running at once.
  MEETING_TIMEOUT_SECONDS = 5

  # A second source image, narrower than the top of the ladder, so only the
  # 702px width is built for it.
  SMALL_NAME = "small.png"
  SMALL_GEOMETRY = "800x100"

  # Two source images with the same name in different formats, as a post
  # that keeps a screenshot beside a photograph of the same thing has. Both
  # are wider than the top of the ladder, and they differ in height so that a
  # WebP can be told apart by its shape.
  TWIN_PNG = "plot.png"
  TWIN_JPEG = "plot.jpg"
  TWIN_PNG_GEOMETRY = "2000x300"
  TWIN_JPEG_GEOMETRY = "2000x600"

  # The pool size the tests ask for, so that two widths can run at once on
  # any machine.
  WORKERS = "2"

  # The pool size that makes the plugin work through its list in order.
  ONE_WORKER = "1"

  def setup
    @root = Dir.mktmpdir("images-test")
    FileUtils.mkdir_p(File.join(@root, "assets", "images"))
    draw(SOURCE_NAME, SOURCE_GEOMETRY)

    @previous_workers = ENV.fetch(WorkPool::CORES_ENV, nil)
    ENV[WorkPool::CORES_ENV] = WORKERS
  end

  def teardown
    ENV[WorkPool::CORES_ENV] = @previous_workers
    ResizeProbe.on_resize = nil
    FileUtils.remove_entry(@root)
  end

  # Draws a source image of the given size into the site.
  def draw(name, geometry)
    drawn = system("magick", "-size", geometry, "-seed", SOURCE_SEED,
                   "plasma:", File.join(@root, "assets", "images", name))
    raise "could not draw #{name}" unless drawn
  end

  # Runs the plugin over a site with one page showing the named images in
  # the order given, and returns the page.
  def process(*names)
    names = [SOURCE_NAME] if names.empty?
    tags = names.map { |name| %(<img src="/assets/images/#{name}" alt="">) }
    stylesheet = Page.new(Images::STYLESHEET_URL, STYLESHEET, ".css")
    page = Page.new("/post", tags.join, ".html")

    Images.process(Site.new(@root, [stylesheet, page], [], []))
    page
  end

  # The path of a derivative in the cache, by width and extension, for the
  # wide source image unless another is named.
  def derivative(width, ext, name = SOURCE_NAME)
    File.join(@root, Images::CACHE_DIR, Images::DERIVED_DIR,
              "#{File.basename(name, ".*")}-#{width}w#{ext}")
  end

  # The path in the cache of the WebP made from the named image at a width.
  def webp_of(name, width)
    derivative(width, "#{File.extname(name)}.webp", name)
  end

  # The height of an image file divided into its width, rounded down.
  def shape(path)
    width, height = Images::Dimensions.of(path)
    width / height
  end

  # Every width of the ladder gets a PNG and a WebP, and the page lists the
  # PNGs narrowest first. Checked by running the plugin, looking for the four
  # files in the cache, and reading the widths out of the srcset of the <img>.
  def test_each_width_gets_a_png_and_a_webp
    page = process

    LADDER.each do |width|
      assert_path_exists derivative(width, ".png")
      assert_path_exists webp_of(SOURCE_NAME, width)
    end

    srcset = page.output[/<img [^>]*srcset="([^"]*)"/, 1]
    assert_equal LADDER, srcset.scan(/-(\d+)w\.png /).flatten.map(&:to_i)
  end

  # Two images that differ only in their extension each get a WebP of their
  # own at every width, and neither is written over the other. Checked by
  # running the plugin over a PNG and a JPEG with one name and different
  # shapes, then comparing the shape of each WebP with the shape of the image
  # it is named after.
  def test_images_that_share_a_name_get_separate_webps
    draw(TWIN_PNG, TWIN_PNG_GEOMETRY)
    draw(TWIN_JPEG, TWIN_JPEG_GEOMETRY)
    originals = File.join(@root, "assets", "images")

    process(TWIN_PNG, TWIN_JPEG)

    [TWIN_PNG, TWIN_JPEG].each do |name|
      LADDER.each do |width|
        assert_path_exists webp_of(name, width)
        assert_equal shape(File.join(originals, name)), shape(webp_of(name, width))
      end
    end
  end

  # The two widths of one image are built at the same time, so that one very
  # large image does not hold a single worker for the whole of its ladder.
  # Checked with a block at the start of `resize` that announces its width
  # and waits for the other width's announcement: built in turn, the first
  # width waits until the timeout.
  def test_the_widths_of_one_image_are_built_at_the_same_time
    arrivals = LADDER.to_h { |width| [width, Queue.new] }
    met = Queue.new

    ResizeProbe.on_resize = lambda do |_source, width|
      other = LADDER.find { |candidate| candidate != width }
      arrivals[width] << :here
      met << !arrivals[other].pop(timeout: MEETING_TIMEOUT_SECONDS).nil?
    end

    process

    assert_equal [true, true], Array.new(met.size) { met.pop }
  end

  # The largest image is started first, whatever the order of the page, so
  # that the slowest piece of work is not also the last to begin. Checked
  # with one worker and a page that shows a small image before the wide one,
  # by recording each `resize` in the order the plugin makes them.
  def test_the_largest_image_is_started_first
    draw(SMALL_NAME, SMALL_GEOMETRY)
    ENV[WorkPool::CORES_ENV] = ONE_WORKER
    resized = Queue.new
    ResizeProbe.on_resize = ->(source, width) { resized << [File.basename(source), width] }

    process(SMALL_NAME, SOURCE_NAME)

    expected = [[SOURCE_NAME, LADDER.last], [SOURCE_NAME, LADDER.first],
                [SMALL_NAME, LADDER.first]]
    assert_equal expected, Array.new(resized.size) { resized.pop }
  end
end
