# frozen_string_literal: true
# rbs_inline: enabled

# Sigmold finds behavior that a class's signature and tests do not state.
#
# An agent rewrites a class from its public RBS and its tests only. Sigmold
# loads the original and each rewrite side by side, runs the same random
# operation sequences on all of them, and reports where they differ. A
# difference is behavior nobody wrote down: the owner either makes it a
# contract (adds a test) or marks it free (adds its key to the free list).
#
# The operations come from an explorer, a Ruby file the user writes for one
# class: `plan(random)` returns an operation list, and `run(klass, ops)`
# returns a plain observation (Integer, String, Symbol, nil, true, false,
# Array, Hash). Sigmold owns loading, comparing, shrinking, and grouping.
require_relative "sigmold/version"
require_relative "sigmold/surface"
require_relative "sigmold/hole"

module Sigmold


  # One implementation of the class, loaded under a module of its own so
  # several versions of the same file live in one process.
  class Impl
    attr_reader :label #: String
    attr_reader :klass #: untyped

    # +root+ is the top-level module the file opens, such as "QuintDriver";
    # +const+ is the class path below it, such as "Hold".
    #
    # @rbs label: String
    # @rbs path: String
    # @rbs root: String
    # @rbs const: String
    def initialize(label, path, root:, const:) #: void
      @label = label
      space = "SigmoldImpl#{label.gsub(/[^A-Za-z0-9]/, '_').capitalize}#{object_id}"
      source = File.read(path).gsub(/\b(module|class) #{Regexp.escape(root)}\b/, "\\1 #{space}")
      Object.const_set(space, Module.new)
      Object.class_eval(source, path)
      @klass = const.split("::").reduce(Object.const_get(space)) { _1.const_get(_2) }
      @space = space
    end

    # An error message names the module it was raised in; take that off so
    # two implementations compare by what they say.
    #
    # @rbs value: untyped
    # @rbs return: untyped
    def plain(value)
      case value
      when String then value.gsub("#{@space}::", "")
      when Array then value.map { plain(_1) }
      when Hash then value.to_h { [plain(_1), plain(_2)] }
      else value
      end
    end
  end

  # Where two implementations first disagree on one operation sequence.
  Difference = Data.define(
    :key,  #: String
    :ops,  #: Array[untyped]
    :seen  #: Hash[String, untyped]
  )

  # Runs an explorer against implementations and collects the differences.
  class Comparison
    # @rbs explorer: untyped
    # @rbs impls: Array[Impl]
    # @rbs free: Array[String]
    def initialize(explorer, impls, free: []) #: void
      @explorer = explorer
      @impls = impls
      @free = free
    end

    # Groups by key; each group keeps its shortest shrunk case.
    #
    # @rbs runs: Integer
    # @rbs seed: Integer
    # @rbs return: Hash[String, Array[Difference]]
    def run(runs:, seed:)
      random = Random.new(seed)
      found = Hash.new { |h, k| h[k] = [] } #: Hash[String, Array[Difference]]
      runs.times do
        ops = @explorer.plan(random)
        diff = differ(ops) or next
        next if @free.include?(diff.key)

        found[diff.key] << diff
      end
      found.transform_values { |cases| [shrink(cases.min_by { _1.ops.inspect.size } || raise)] + cases.drop(1) }
    end

    # @rbs ops: Array[untyped]
    # @rbs return: Difference?
    def differ(ops)
      seen = @impls.to_h { [_1.label, observe(_1, ops)] }
      return nil if seen.values.uniq.size == 1

      Difference.new(key: key_of(seen), ops:, seen:)
    end

    private

    # @rbs impl: Impl
    # @rbs ops: Array[untyped]
    # @rbs return: untyped
    def observe(impl, ops)
      impl.plain(@explorer.run(impl.klass, ops))
    rescue Exception => e # rubocop:disable Lint/RescueException
      impl.plain([:crashed, e.class.name, e.message])
    end

    # The key names the first step where the observations part, and which
    # implementations agree there, so one key is one question for the owner.
    #
    # @rbs seen: Hash[String, untyped]
    # @rbs return: String
    def key_of(seen)
      firsts = seen.transform_values { @explorer.respond_to?(:steps) ? @explorer.steps(_1) : [_1] }
      length = firsts.values.map(&:size).max || 0
      index = (0...length).find { |i| firsts.values.map { _1[i] }.uniq.size > 1 } || length
      at = firsts.values.map { _1[index] }
      # The step one version names most exactly, such as an argument it could
      # not build, names the question better than the first version's.
      named = (@explorer.respond_to?(:telling?) && at.find { @explorer.telling?(_1) }) || at.first
      step = @explorer.respond_to?(:label) ? @explorer.label(named) : "step #{index}"
      groups = firsts.group_by { |_, steps| steps[index] }.values.map { |pairs| pairs.map(&:first).sort.join("=") }
      "#{step}: #{groups.sort.join(' | ')}"
    end

    # Drops operations one at a time while the same difference remains.
    #
    # @rbs diff: Difference
    # @rbs return: Difference
    def shrink(diff)
      loop do
        smaller = diff.ops.each_index.lazy.filter_map do |i|
          # An explorer can keep an operation the rest depend on, such as
          # the call that makes the object.
          next if @explorer.respond_to?(:kept?) && @explorer.kept?(diff.ops[i])

          ops = diff.ops.dup.tap { _1.delete_at(i) }
          again = differ(ops)
          again if again && again.key == diff.key
        end.first
        return diff unless smaller

        diff = smaller
      end
    end
  end

  # The key of a step whose argument could not be built (Explore#label).
  FOLLOWS = "an argument of "

  # Writes the report: one section per key, most frequent first, with the
  # shrunk operations and what each implementation did.
  #
  # @rbs found: Hash[String, Array[Difference]]
  # @rbs impls: Array[Impl]
  # @rbs runs: Integer
  # @rbs explorer: untyped
  # @rbs return: String
  def self.report(found, impls, runs:, explorer: nil)
    # An argument that one version could not build, such as an object its
    # `new` refused, follows from the question about that `new` when the
    # versions split the same way; it is no question of its own.
    split = ->(key) { key.split(": ", 2).last }
    follows = found.keys.select do |k|
      k.start_with?(FOLLOWS) && found.keys.any? { |o| !o.start_with?(FOLLOWS) && split.(o) == split.(k) }
    end
    asked = found.reject { |k, _| follows.include?(k) }
    lines = ["#{runs} runs, #{found.values.sum(&:size)} differ, #{asked.size} questions"]
    asked.sort_by { -_2.size }.each_with_index do |(key, cases), n|
      first = cases.first or next
      lines << "" << "#{n + 1}. [#{cases.size}] #{key}"
      lines << "   #{triage(key, impls)}"
      if explorer.respond_to?(:describe)
        # Each step is the same up to the last call, so only the last call's
        # outcome differs; print the calls as Ruby and that outcome.
        explorer.describe(first.ops).each { lines << "     #{_1}" }
        first.seen.each { |label, seen| lines << "   #{label}: #{outcome(seen)}" }
      else
        lines << "   ops: #{first.ops.inspect}"
        first.seen.each { |label, seen| lines << "   #{label}: #{seen.inspect}" }
      end
      follows.select { split.(_1) == split.(key) }.each do |k|
        lines << "   the same split stops #{found.fetch(k).size} more runs: #{k.split(': ', 2).first}"
      end
    end
    lines.join("\n") + "\n"
  end

  # The last step of an observation, as a person reads it.
  #
  # @rbs seen: untyped
  # @rbs return: String
  def self.outcome(seen)
    step = seen.is_a?(Array) ? seen.last : seen
    return seen.inspect unless step.is_a?(Array)

    _, kind, *rest = step
    last = rest.last
    saw = last.is_a?(Array) && last[0] == :yielded ? rest.pop && last[1] : nil
    text = kind == :ok ? "=> #{rest.first.inspect}" : "raises #{rest.join(': ')}"
    saw ? "#{text}, the block saw #{saw.inspect}" : text
  end

  # The first label is the original. When every rewrite agrees and only the
  # original differs, the original may hold an accident; when rewrites
  # disagree with each other, the spec is open.
  #
  # @rbs key: String
  # @rbs impls: Array[Impl]
  # @rbs return: String
  def self.triage(key, impls)
    groups = key.split(": ", 2).last.to_s.split(" | ").map { _1.split("=") }
    original = impls.first&.label
    rewrites = impls.drop(1).map(&:label)
    # Poured from a mold with no code yet, every version is a rewrite.
    return "the rewrites disagree: open spec, decide contract or free" if original.to_s.start_with?("rewrite")

    if rewrites.size > 1 && groups.any? { |g| g.sort == rewrites.sort }
      "the rewrites agree and the original differs: check the original"
    elsif rewrites.size > 1 && groups.none? { |g| (rewrites - g).empty? }
      "the rewrites disagree: open spec, decide contract or free"
    else
      "#{original} and the rewrite differ: decide contract or free"
    end
  end
end
