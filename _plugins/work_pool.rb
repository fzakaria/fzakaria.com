# frozen_string_literal: true

require "etc"

# Runs a block over a list on several threads at once.
#
# images.rb and plotnine.rb spend nearly all of their time waiting on a
# subprocess: `magick` for every derivative, `python3` for every chart. One
# at a time that was 147 of the 153 seconds a cold build took, with every
# core but one idle. A Ruby thread blocked on a child process does not hold
# the interpreter lock, so plain threads are enough to run the children side
# by side, and the pool needs neither forked workers nor a gem.
#
# The cold build is the one that matters. A laptop keeps .image-cache and
# .plotnine-cache between builds, but `nix build` starts from an empty
# sandbox every time and pays for every derivative and every chart.
#
# A block given to WorkPool.each runs on a thread other than the caller's.
# The block must only touch state that belongs to its own item, or state
# that is safe to share: appending to an Array is, memoising with `||=` is
# only when the value is the same whichever thread computes it.
module WorkPool
  # Nix sets this in the build sandbox to the cores the build may use.
  CORES_ENV = "NIX_BUILD_CORES"

  # How many threads a call starts when the caller does not say.
  #
  # Inside a Nix build that is what Nix allotted, so `--cores 4` is obeyed.
  # Unset, or the 0 older Nix versions pass to mean "every core", falls back
  # to the number of processors this process may run on.
  def self.size
    allotted = Integer(ENV.fetch(CORES_ENV, "0"), exception: false) || 0
    return allotted if allotted.positive?

    Etc.nprocessors
  end

  # Yields every item of the list to the block, several at a time, and
  # returns once all of them are done.
  #
  # The first error a block raises is raised here after the threads have
  # stopped. The remaining items are dropped at that point: an error is a
  # failed build, and there is nothing to gain from finishing the others.
  def self.each(items, workers: size, &block)
    queue = Queue.new
    items.each { |item| queue << item }
    queue.close

    # Never more threads than items: a single image needs one thread.
    count = [workers, queue.size].min
    failures = Queue.new

    threads = Array.new(count) do
      Thread.new { drain(queue, failures, &block) }
    end
    threads.each(&:join)

    raise failures.pop unless failures.empty?
  end

  # One thread's share of the work: items off the queue until the queue is
  # empty. An error empties the queue, which stops the other threads after
  # the item each of them is on.
  def self.drain(queue, failures)
    while (item = queue.pop)
      yield item
    end
  rescue StandardError => e
    failures << e
    queue.clear
  end

  private_class_method :drain
end
