# rbs_inline: enabled
Item = Data.define(
  :name,  #: String
  :price, #: Integer
)

class Cart
  # @rbs (Array[Item], Integer?) -> Integer
  def total(items, coupon)
    sum = items.sum(&:price)
    Sigmold.hole("total")
  end

  # @rbs (Array[Item]) -> Hash[String, Integer]
  def index(items)
    items.to_h { |i| Sigmold.hole("pair") }
  end
end
