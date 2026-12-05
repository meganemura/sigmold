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
  end
end
