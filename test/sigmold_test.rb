# frozen_string_literal: true

require "minitest/autorun"
require "sigmold"

class SigmoldTest < Minitest::Test
  FIXTURES = File.expand_path("fixtures", __dir__)

  module CounterExplorer
    module_function

    def plan(r) = Array.new(r.rand(1..6)) { r.rand(-3..3) }

    def run(klass, ops)
      c = klass.new
      ops.map { c.add(_1) && c.value }
    end

    def steps(observation) = observation

    def label(step) = step.nil? ? "end" : "value"
  end

  def impls(*names)
    names.map { Sigmold::Impl.new(_1, File.join(FIXTURES, "counter_#{_1}.rb"), root: "Demo", const: "Counter") }
  end

  def test_two_versions_of_one_file_load_side_by_side
    a, b = impls("a", "b")
    assert_equal(-1, a.klass.new.add(-1))
    assert_equal 0, b.klass.new.add(-1)
  end

  def test_a_difference_is_shrunk_to_the_one_operation_that_shows_it
    found = Sigmold::Comparison.new(CounterExplorer, impls("a", "b")).run(runs: 200, seed: 3)

    assert_equal ["value: a | b"], found.keys
    ops = found.values.first.first.ops
    assert_equal 1, ops.size
    assert_predicate ops.first, :negative?
  end

  def test_the_same_file_twice_finds_nothing
    a = Sigmold::Impl.new("a", File.join(FIXTURES, "counter_a.rb"), root: "Demo", const: "Counter")
    a2 = Sigmold::Impl.new("a2", File.join(FIXTURES, "counter_a.rb"), root: "Demo", const: "Counter")

    assert_empty Sigmold::Comparison.new(CounterExplorer, [a, a2]).run(runs: 200, seed: 1)
  end

  def test_a_key_on_the_free_list_is_not_reported
    found = Sigmold::Comparison.new(CounterExplorer, impls("a", "b"), free: ["value: a | b"]).run(runs: 200, seed: 3)

    assert_empty found
  end

  def test_an_argument_a_new_refused_follows_from_the_question_about_that_new
    diff = ->(ops) { Sigmold::Difference.new(key: "", ops:, seen: { "a" => 1, "b" => 2 }) }
    found = {
      "new -> returns: a | b" => [diff.([1])],
      "an argument of eq? -> raises ArgumentError: a | b" => [diff.([2]), diff.([3])],
      "an argument of lt? -> raises ArgumentError: a=b | c" => [diff.([4])]
    }
    report = Sigmold.report(found, impls("a", "b"), runs: 10)

    assert_match(/^10 runs, 4 differ, 2 questions$/, report)
    assert_match(/^   the same split stops 2 more runs: an argument of eq\? -> raises ArgumentError$/, report)
    assert_match(/^\d\. \[1\] an argument of lt\?/, report)
  end

  def test_a_test_for_an_answer_writes_a_literal_only_for_a_plain_value
    assert_equal 'assert_equal(["", ""], W.lines("\n"))', Sigmold.assertion('W.lines("\n")', 'W.lines("\n")', [[:lines, :ok, ["", ""]]])
    assert_equal "assert_nil(c.get(1))", Sigmold.assertion("c.get(1)", "c.get(1)", [[:get, :ok, nil]])
    assert_equal "assert_raises(ArgumentError) { C.new(0) }", Sigmold.assertion("c = C.new(0)", "C.new(0)", [[:new, :err, "ArgumentError"]])
    assert_equal "c.item  # returns #{["Shop::Item", { name: "a" }].inspect}", Sigmold.assertion("c.item", "c.item", [[:item, :ok, ["Shop::Item", { name: "a" }]]])
  end

  def test_the_public_surface_drops_private_methods_and_instance_variables
    rbs = <<~RBS
      class Hold
        @held: Hash[String, Fiber]

        def start: (String) -> untyped

        private def self.helper: () -> void

        private

        def run: () -> void
      end
    RBS

    assert_equal <<~RBS, Sigmold::Surface.public_only(rbs)
      class Hold
        def start: (String) -> untyped
      end
    RBS
  end
end
