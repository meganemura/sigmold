# rbs_inline: enabled
class Loose
  # @rbs (Integer | String) -> Integer
  def f(x)
    case x
    in Integer then x
    in String then 0
    end
  end

  # @rbs () -> Integer
  def g
    y = 1 #: untyped
    z = []
    y + z.size # steep:ignore
  end

  def i(_) = nil
  attr_reader :a
end
