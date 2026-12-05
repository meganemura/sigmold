# frozen_string_literal: true

require "minitest/autorun"
require "sigmold"

class ToolsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_holes_name_the_wanted_type_and_the_variables_in_scope
    require "sigmold/holes"
    found = Sigmold::Holes.find(File.join(ROOT, "test/fixtures/holes"))

    total, pair = found
    assert_equal ["lib/shop.rb", 11, "total", "::Integer"], [total.path, total.line, total.name, total.wanted]
    assert_equal "(::Integer | nil)", total.locals["coupon"]
    assert_equal "::Hash::_Pair[::String, ::Integer]", pair.wanted
    assert_equal "::Item", pair.locals["i"]
  end

  def test_surface_names_a_private_method_the_signature_shows_and_a_method_it_lacks
    require "sigmold/surface_check"
    dir = File.join(ROOT, "test/fixtures/surface")
    load File.join(dir, "lib/shelf.rb")
    gaps = Sigmold::SurfaceCheck.gaps(Shelf, sig: [File.join(dir, "sig")], lib: File.join(dir, "lib"))

    assert_equal [["Shelf.extra", :only_in_lib], ["Shelf.helper", :only_in_sig]], gaps.map { [_1.method, _1.where] }.sort
  end

  def test_a_hole_raises_and_absurd_refuses_the_case_it_rules_out
    assert_raises(NotImplementedError) { Sigmold.hole("x") }
    error = assert_raises(ArgumentError) { Sigmold.absurd(:green) }
    assert_equal "sigmold: a case the signature rules out was reached: :green", error.message
  end
end
