# frozen_string_literal: true

require "minitest/autorun"
require "shop"

class CartTest < Minitest::Test
  TEA = Shop::Item.new(name: "tea", price: 300)
  CAKE = Shop::Item.new(name: "cake", price: 450)

  def test_an_item_added_twice_adds_to_its_quantity
    cart = Shop::Cart.new.add(TEA).add(TEA, 2)

    assert_equal 3, cart.count
    assert_equal 900, cart.total
  end

  def test_the_same_name_at_another_price_is_a_line_of_its_own
    cart = Shop::Cart.new.add(TEA).add(Shop::Item.new(name: "tea", price: 200), 2)

    assert_equal 3, cart.count
    assert_equal 700, cart.total
    assert cart.remove("tea")
    assert_equal 0, cart.count
  end

  def test_a_quantity_below_one_is_refused
    assert_raises(ArgumentError) { Shop::Cart.new.add(TEA, 0) }
  end

  def test_remove_takes_every_unit_and_says_whether_it_was_there
    cart = Shop::Cart.new.add(TEA, 2).add(CAKE)

    assert cart.remove("tea")
    refute cart.remove("tea")
    assert_equal 1, cart.count
  end

  def test_a_coupon_takes_a_percent_off_rounded_down
    cart = Shop::Cart.new.add(TEA).add(CAKE)

    assert_equal 742, cart.total(coupon: 1)
    assert_equal 0, cart.total(coupon: 100)
    assert_raises(ArgumentError) { cart.total(coupon: 101) }
  end

  def test_an_item_has_a_name_and_a_price
    assert_equal ["tea", 300], [TEA.name, TEA.price]
  end
end
