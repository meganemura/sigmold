# frozen_string_literal: true

module Shop
  Item = Data.define(:name, :price)

  class Cart
    def initialize
      @lines = {}
    end

    def add(item, qty = 1)
      raise ArgumentError, "qty must be 1 or more" if qty < 0

      @lines[item] = @lines.fetch(item, 0) + qty
      self
    end

    def remove(name)
      !@lines.reject! { |item, _| item.name == name }.nil?
    end

    def count
      @lines.values.sum
    end

    def total(coupon: nil)
      sum = @lines.sum { |item, qty| item.price * qty }
      return sum if coupon.nil?
      raise ArgumentError, "coupon must be 0 to 100" unless (0..100).cover?(coupon)

      (sum * (100 - coupon) / 100.0).round
    end
  end
end
