# frozen_string_literal: true

# Tests for the cache key of _plugins/plotnine.rb, which decides whether a
# chart is drawn again or read from .plotnine-cache.
#
# Each test writes a data file into a temporary site directory, asks the
# renderer for the key of a fence that reads the file, and compares keys
# before and after a change. No chart is drawn and Python is not started:
# the plotnine version that the key includes is replaced with a constant.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/plotnine_test.rb

require "minitest/autorun"
require "jekyll"
require "tmpdir"
require_relative "../../_plugins/plotnine"

class PlotnineCacheKeyTest < Minitest::Test
  # The only part of a Jekyll site the cache key reads.
  Site = Struct.new(:source)

  # Stands in for the plotnine and Python versions, which the renderer
  # otherwise asks Python for.
  PINNED_VERSION = "0.0.0 test"

  # The data file of the fence below, relative to the site.
  DATA_FILE = "_data/runs.csv"

  # A fence that reads the data file, as a post writes one.
  FENCE = <<~PYTHON
    import pandas as pd
    from plotnine import *

    df = pd.read_csv("#{DATA_FILE}", comment="#")
    plot = ggplot(df, aes("n", "seconds")) + geom_line()
  PYTHON

  # A fence that carries its numbers itself and names no file.
  INLINE_FENCE = <<~PYTHON
    import pandas as pd
    from plotnine import *

    df = pd.DataFrame({"n": [1, 2], "seconds": [1.0, 1.9]})
    plot = ggplot(df, aes("n", "seconds")) + geom_line()
  PYTHON

  def setup
    @root = Dir.mktmpdir("plotnine-test")
    FileUtils.mkdir_p(File.join(@root, File.dirname(DATA_FILE)))
    write_data("n,seconds\n1,1.0\n")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def write_data(content)
    File.write(File.join(@root, DATA_FILE), content)
  end

  # The cache key the renderer gives a fence in the temporary site.
  def key(source)
    renderer = Plotnine::Renderer.new(Site.new(@root))
    renderer.define_singleton_method(:version) { PINNED_VERSION }
    renderer.send(:cache_key, source)
  end

  # A change to the data file a fence reads gives the fence a new key, so the
  # chart is drawn again. Checked by taking the key, rewriting the CSV with
  # another number, and asserting that the key differs.
  def test_key_changes_when_the_data_file_changes
    before = key(FENCE)
    write_data("n,seconds\n1,2.0\n")

    refute_equal before, key(FENCE)
  end

  # The key is stable while neither the fence nor its data file changes, so
  # a cached chart is found again. Checked by taking the key twice.
  def test_key_is_stable_for_unchanged_data
    assert_equal key(FENCE), key(FENCE)
  end

  # A fence that names no file keeps its key when a data file of the site
  # changes: only the files a fence names count. Checked by taking the key of
  # a fence with inline numbers before and after rewriting the CSV.
  def test_key_ignores_files_the_fence_does_not_name
    before = key(INLINE_FENCE)
    write_data("n,seconds\n1,2.0\n")

    assert_equal before, key(INLINE_FENCE)
  end

  # A string that names no file of the site, such as a column name or a path
  # outside the site, is not read. Checked by listing the data files of a
  # fence whose strings are a column, a missing file, /etc/hostname and a
  # facet formula, which starts with the tilde Ruby reads as a home directory.
  def test_data_files_are_the_existing_files_of_the_site
    source = <<~PYTHON
      df = pd.read_csv("#{DATA_FILE}")
      other = pd.read_csv("_data/missing.csv")
      host = open("/etc/hostname").read()
      plot = ggplot(df, aes("n", "seconds")) + facet_wrap("~metric")
    PYTHON

    assert_equal [File.join(@root, DATA_FILE)], Plotnine.data_files(source, @root)
  end
end

# Tests for how _plugins/plotnine.rb draws the charts of a whole site: every
# chart that is not in .plotnine-cache is drawn once, before any page is
# rewritten.
#
# Each test builds a temporary site out of plain structs whose pages carry
# plotnine fences in the plain shape kramdown emits, and runs the renderer
# over them. Python is not started: the renderer's `draw` is replaced with a
# method that records the source it was given and returns a small SVG.
class PlotnineDrawTest < Minitest::Test
  # The parts of a Jekyll site and of a page that the renderer reads.
  Site = Struct.new(:source, :pages, :documents)
  Page = Struct.new(:output, :output_ext, :relative_path)

  # Stands in for the plotnine and Python versions, as in the test above.
  PINNED_VERSION = "0.0.0 test"

  # What the replaced `draw` returns for every chart.
  DRAWN_SVG = %(<svg xmlns="http://www.w3.org/2000/svg"><text>chart</text></svg>)

  # Two charts with different sources.
  LINE_CHART = "plot = ggplot(df) + geom_line()"
  POINT_CHART = "plot = ggplot(df) + geom_point()"

  def setup
    @root = Dir.mktmpdir("plotnine-test")
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  # A page whose HTML is one plain fence per source.
  def page(name, *sources)
    fences = sources.map do |source|
      %(<pre><code class="language-plotnine">#{source}\n</code></pre>)
    end

    Page.new(fences.join("\n"), ".html", name)
  end

  # A renderer over the pages that records each source `draw` is asked for in
  # the returned queue, and never starts Python.
  def renderer(pages)
    drawn = Queue.new
    renderer = Plotnine::Renderer.new(Site.new(@root, pages, []))
    renderer.define_singleton_method(:version) { PINNED_VERSION }
    renderer.define_singleton_method(:require_python) { nil }
    renderer.define_singleton_method(:draw) do |source, _document|
      drawn << source
      DRAWN_SVG
    end

    [renderer, drawn]
  end

  # The sources a renderer drew, sorted.
  def sources(drawn)
    Array.new(drawn.size) { drawn.pop }.sort
  end

  # A chart that two pages share is drawn once, and every fence becomes a
  # figure. Checked by rendering a post and a feed that repeat one chart
  # beside a second chart, and comparing the drawn sources and the output.
  def test_each_distinct_chart_is_drawn_once
    post = page("post.md", LINE_CHART, POINT_CHART)
    feed = page("feed.html", LINE_CHART)
    renderer, drawn = renderer([post, feed])

    renderer.process

    assert_equal ["#{LINE_CHART}\n", "#{POINT_CHART}\n"], sources(drawn)
    assert_equal 2, post.output.scan('<figure class="plotnine">').size
    assert_equal 1, feed.output.scan('<figure class="plotnine">').size
    refute_includes post.output, "language-plotnine"
  end

  # A chart already in the cache is not drawn again. Checked by rendering the
  # same page with two renderers in turn and asserting the second drew
  # nothing.
  def test_a_cached_chart_is_not_drawn
    first, = renderer([page("post.md", LINE_CHART)])
    first.process

    second, drawn = renderer([page("post.md", LINE_CHART)])
    second.process

    assert_empty sources(drawn)
  end

  # The charts are drawn before any page is rewritten, which is what lets
  # them be drawn at the same time. Checked by a `draw` that reads the pages
  # and records whether any of them already carries a figure.
  def test_charts_are_drawn_before_pages_are_rewritten
    pages = [page("a.md", LINE_CHART), page("b.md", POINT_CHART)]
    renderer, = renderer(pages)
    rewritten = Queue.new
    renderer.define_singleton_method(:draw) do |_source, _document|
      rewritten << pages.any? { |page| page.output.include?("<figure") }
      DRAWN_SVG
    end

    renderer.process

    assert_equal [false, false], Array.new(rewritten.size) { rewritten.pop }
  end
end
