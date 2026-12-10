# frozen_string_literal: true
# rbs_inline: enabled

module Sigmold
  # The type of a hole. No other type accepts it, so Steep names the type
  # each hole must become ("Cannot allow method body have type ::Sigmold::Hole
  # because declared as type ::Integer"), where `raise NotImplementedError`
  # would pass in silence.
  class Hole
  end

  # Write `Sigmold.hole("name")` where code is still to be poured in.
  #
  # @rbs name: String
  # @rbs return: Hole
  def self.hole(name = "")
    raise NotImplementedError, "sigmold: the hole #{name} is not filled"
  end

  # Put it in the `else` of a `case/when` that names every case. When a case
  # is left, Steep names its type ("Cannot pass a value of type ::Tri as an
  # argument of type bot"). Steep does not type `case/in`, so use `case/when`.
  #
  # A call that reaches it breaks `bot` on purpose, so a runtime check of the
  # signature skips it.
  # @rbs %a{rbs:test:skip}
  # @rbs value: bot
  # @rbs return: bot
  def self.absurd(value)
    shown = value #: untyped
    raise ArgumentError, "sigmold: a case the signature rules out was reached: #{shown.inspect}"
  end
end
