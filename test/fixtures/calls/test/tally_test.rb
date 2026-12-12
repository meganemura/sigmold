# frozen_string_literal: true

require "minitest/autorun"
require "tally"

class TallyTest < Minitest::Test
  def test_bump_counts_up
    counter = Tally::Counter.new
    counter.bump

    assert_equal 1, counter.value
    assert_equal 1, counter.send(:peek)
    assert_equal 1, Tally::Plain.new.go
    assert_equal "1", Tally::Plain.name(1)
    # minitest calls `>`, and Comparable calls `<=>`: the test still made the call.
    assert_operator counter, :>, Tally::Counter.new
  end
end

class LabelTest < Minitest::Test
  def test_label
    assert_equal "label", Tally::Label.make.to_s
  end
end
