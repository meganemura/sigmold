class Draft
  def total(n)
    Sigmold.hole("total")
  end

  def other(flag)
    flag ? Sigmold.hole("other") : "not an integer"
  end
end
