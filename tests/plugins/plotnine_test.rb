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
