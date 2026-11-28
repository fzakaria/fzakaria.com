# frozen_string_literal: true

# Tests for _plugins/work_pool.rb, the thread pool images.rb and plotnine.rb
# hand their subprocess work to.
#
# Each test gives the pool a short list and a block, and checks what the block
# saw. No subprocess is started: the blocks only record their items or wait
# on each other.
#
# Run from the checkout root inside `nix develop`:
#   ruby tests/plugins/work_pool_test.rb

require "minitest/autorun"
require "etc"
require "timeout"
require_relative "../../_plugins/work_pool"

class WorkPoolTest < Minitest::Test
  # How long a block waits for the other block before the test gives up. Two
  # blocks that run at once meet in microseconds; two that run in turn never
  # meet at all.
  MEETING_TIMEOUT_SECONDS = 5

  # The pool size the environment tests ask for through NIX_BUILD_CORES.
  REQUESTED_CORES = 3

  # Runs the block with NIX_BUILD_CORES set to a value, or unset for nil, and
  # puts the previous value back afterwards.
  def with_build_cores(value)
    previous = ENV.fetch(WorkPool::CORES_ENV, nil)
    ENV[WorkPool::CORES_ENV] = value
    yield
  ensure
    ENV[WorkPool::CORES_ENV] = previous
  end

  # Every item reaches the block exactly once. Checked by pushing each item
  # the block is given onto a queue and comparing the sorted result with the
  # input.
  def test_each_item_is_visited_once
    items = (1..50).to_a
    seen = Queue.new

    WorkPool.each(items) { |item| seen << item }

    assert_equal items, Array.new(seen.size) { seen.pop }.sort
  end

  # Two items are worked on at the same time. Checked with two blocks that
  # each announce themselves and then wait for the other's announcement: run
  # in turn, the first would wait until the timeout.
  def test_items_run_at_the_same_time
    arrivals = { first: Queue.new, second: Queue.new }
    other = { first: :second, second: :first }

    Timeout.timeout(MEETING_TIMEOUT_SECONDS) do
      WorkPool.each(arrivals.keys, workers: arrivals.size) do |name|
        arrivals[name] << :here
        arrivals[other[name]].pop
        arrivals[other[name]] << :here
      end
    end

    pass
  end

  # A block that raises fails the whole call with that error, so a chart that
  # cannot be drawn still stops the build. Checked by raising from one item
  # of several and asserting the error reaches the caller.
  def test_an_error_in_a_block_reaches_the_caller
    error = assert_raises(RuntimeError) do
      WorkPool.each([1, 2, 3, 4]) do |item|
        raise "item #{item} failed" if item == 2
      end
    end

    assert_equal "item 2 failed", error.message
  end

  # An empty list starts no threads and returns. Checked by passing a block
  # that fails the test if it ever runs.
  def test_an_empty_list_is_a_no_op
    WorkPool.each([]) { flunk "the block ran for an empty list" }

    pass
  end

  # Inside a Nix build the pool takes the size Nix allotted the build.
  # Checked by setting NIX_BUILD_CORES and reading the size back.
  def test_size_follows_nix_build_cores
    with_build_cores(REQUESTED_CORES.to_s) do
      assert_equal REQUESTED_CORES, WorkPool.size
    end
  end

  # Outside a Nix build, and for the 0 that older Nix versions pass to mean
  # "every core", the pool is as large as the machine. Checked by reading the
  # size with the variable unset and with it set to 0.
  def test_size_falls_back_to_the_machine
    with_build_cores(nil) { assert_equal Etc.nprocessors, WorkPool.size }
    with_build_cores("0") { assert_equal Etc.nprocessors, WorkPool.size }
  end
end
