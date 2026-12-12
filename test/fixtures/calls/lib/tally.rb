# frozen_string_literal: true

module Tally
  class Counter
    include Comparable

    def initialize = @n = 0
    def <=>(other) = value <=> other.value
    def bump = @n += 1
    def value = @n
    def snapshot = read_at(120)
    def reset = @n = 0

    private

    def peek = @n
    def read_at(depth) = depth.zero? ? value : read_at(depth - 1)
  end
end

module Tally
  class Plain
    def self.name(id) = id.to_s
    def go = 1
  end
end

module Tally
  class Label
    def inspect = "label"
    alias to_s inspect

    def self.build = new

    class << self
      alias make build
    end
  end
end
