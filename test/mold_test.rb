# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require "fileutils"
require "sigmold"

# The checks of a mold, each on a small project that shows one thing.
class MoldTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)
  FIXTURES = File.join(ROOT, "test/fixtures")
  SHOP = File.join(ROOT, "examples/shop")

  def test_strict_names_each_way_code_gets_past_its_types
    require "sigmold/strict"
    found = Sigmold::Strict.find(File.join(FIXTURES, "strict"))

    # `attr_reader :a` in Ruby implements `a`; `b` and `h` have no code.
    assert_equal [
      ["lib/loose.rb", 2, "MethodDefinitionMissing"],
      ["lib/loose.rb", 2, "MethodDefinitionMissing"],
      ["lib/loose.rb", 5, "UnsupportedSyntax"],
      ["lib/loose.rb", 13, "untyped comment"],
      ["lib/loose.rb", 14, "UnannotatedEmptyCollection"],
      ["lib/loose.rb", 15, "steep:ignore"],
      ["sig/loose.rbs", 6, "untyped in sig"]
    ], found.map { [_1.path, _1.line, _1.rule] }
    assert_equal ["::Loose#b", "::Loose#h"], found.select { _1.rule == "MethodDefinitionMissing" }.map { _1.message[/`(.*)`/, 1] }.sort
  end

  def test_strict_leaves_a_hole_to_holes
    require "sigmold/strict"

    assert_empty Sigmold::Strict.find(File.join(FIXTURES, "holes"))
  end

  def test_strict_keeps_an_error_that_only_encloses_a_hole_and_skips_a_reopened_core_class
    require "sigmold/strict"
    found = Sigmold::Strict.find(File.join(FIXTURES, "strict_holes"))

    assert_equal [["lib/draft.rb", 6, "MethodBodyTypeMismatch"]], found.map { [_1.path, _1.line, _1.rule] }
  end

  def test_strict_reads_a_signature_folder_named_by_its_full_path
    require "sigmold/strict"
    Dir.mktmpdir do |dir|
      FileUtils.cp_r(File.join(FIXTURES, "holes", "lib"), dir)
      FileUtils.cp_r(File.join(FIXTURES, "holes", "sig"), dir)
      File.write(File.join(dir, "Steepfile"), %(target :lib do\n  signature "sig", "#{ROOT}/sig"\n  check "lib"\nend\n))

      assert_empty Sigmold::Strict.find(dir)
    end
  end

  def test_signature_reads_each_manifest_alongside_explicit_libraries
    require "sigmold/signature"
    Dir.mktmpdir do |root|
      dirs = %w[shop extra].map { |name| File.join(root, name) }
      dirs.each { Dir.mkdir(_1) }
      File.write(File.join(dirs.first, "manifest.yaml"), "dependencies:\n  - name: date\n")
      File.write(File.join(dirs.last, "manifest.yaml"), "dependencies:\n  - name: pathname\n")
      File.write(File.join(dirs.first, "shop.rbs"), <<~RBS)
        class Shop
          def export: (Date, Pathname, URI::Generic) -> void
        end
      RBS

      signature = Sigmold::Signature.new(dirs, libraries: %w[uri])
      assert_includes signature.surface("Shop").map(&:id), "Shop#export"
    end
  end

  def test_calls_names_a_call_past_the_signature_and_a_method_no_test_calls
    require "sigmold/calls"
    dir = File.join(FIXTURES, "calls")
    seen, status = Dir.chdir(dir) { Sigmold::Calls.record("Tally", %w[ruby -Ilib test/tally_test.rb], out: File::NULL) }
    gaps = Sigmold::Calls.gaps(seen, Sigmold::Signature.new([File.join(dir, "sig")]), "Tally")

    assert_predicate status, :success?
    # snapshot recurses through read_at and calls value. Only calls
    # originating in the test should contribute to coverage.
    assert_includes seen, "Tally::Counter#snapshot"
    refute_includes seen, "Tally::Counter#read_at"
    assert_equal [["Tally::Counter#peek", :outside_sig, "test/tally_test.rb:12"], ["Tally::Counter#reset", :untested],
                  ["Tally::Label#inspect", :untested], ["Tally::Label.build", :untested]],
                 gaps.map { [_1.id, _1.where, (_1.at if _1.where == :outside_sig)].compact }
  end

  def test_calls_credits_an_override_to_its_inherited_public_signature
    require "sigmold/calls"
    signature = Sigmold::Signature.new([File.join(FIXTURES, "surface/sig")])
    seen = %w[Shelf::Child#label Shelf::Child.size Shelf::Child#secret Shelf::Child#added
              Shelf::Child#to_s Shelf::Unknown#label].to_h { [_1, "test/read.rb:3"] }
    gaps = Sigmold::Calls.gaps(seen, signature, "Shelf")

    assert_equal %w[Shelf::Child#added Shelf::Child#secret Shelf::Child#to_s Shelf::Unknown#label],
                 gaps.select { _1.where == :outside_sig }.map(&:id)
    refute_includes gaps.map(&:id), "Shelf::Parent#label"
    refute_includes gaps.map(&:id), "Shelf::Parent.size"
  end

  def test_calls_tracks_an_extended_module_to_its_instance_side
    require "sigmold/calls"
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "shop.rbs"), <<~RBS)
        module Shop
          module Price
            def amount: () -> Integer
            def self.amount: () -> Integer
          end
          class Item
            extend Price
          end
        end
      RBS
      seen = { "Shop::Item.amount" => "test/shop.rb:1" }
      gaps = Sigmold::Calls.gaps(seen, Sigmold::Signature.new([dir]), "Shop")
      assert_equal [["Shop::Price.amount", :untested]], gaps.map { [_1.id, _1.where] }
    end
  end

  class TaggedReturn
    def result
      yield 1 if block_given?
      [:yielded, 42]
    end
  end

  def test_an_array_returning_the_yield_tag_is_still_the_result
    require "sigmold/explore"
    explorer = Sigmold::Explore.new(Sigmold::Signature.new([File.join(SHOP, "sig")]), "Shop::Cart", root: "Shop")
    seen = explorer.run(TaggedReturn, [[:new, [], {}], [:result, [], {}], [:result, [], {}, [1, nil]]])

    assert_equal "=> [:yielded, 42]", Sigmold.outcome(seen.take(2))
    assert_equal "assert_equal([:yielded, 42], c.result)", Sigmold.assertion("c.result", "c.result", seen.take(2))
    assert_equal "=> [:yielded, 42], the block saw [[1]]", Sigmold.outcome(seen)
    assert_equal "assert_equal([:yielded, 42], c.result { nil })  # the block saw [[1]]",
                 Sigmold.assertion("c.result { nil }", "c.result { nil }", seen)
    assert_equal "result -> returns", explorer.label(seen[1])
    assert_equal "result -> returns", explorer.label(seen[2])
  end

  def test_the_explorer_from_the_signature_finds_what_a_rewrite_changed
    require "sigmold/explore"
    explorer = Sigmold::Explore.new(Sigmold::Signature.new([File.join(SHOP, "sig")]), "Shop::Cart", root: "Shop")
    impls = [["original", File.join(SHOP, "lib/shop.rb")], ["rewrite", File.join(FIXTURES, "shop_rewrite.rb")]]
            .map { Sigmold::Impl.new(_1, _2, root: "Shop", const: "Cart") }
    found = Sigmold::Comparison.new(explorer, impls).run(runs: 300, seed: 1)

    assert_empty explorer.skipped
    assert_equal ["add -> raises ArgumentError: original | rewrite", "total -> returns: original | rewrite"], found.keys.sort
    ops = found["add -> raises ArgumentError: original | rewrite"].first.ops
    assert_equal [:new, :add], ops.map(&:first)
  end

  def test_the_explorer_finds_nothing_between_a_file_and_itself
    require "sigmold/explore"
    explorer = Sigmold::Explore.new(Sigmold::Signature.new([File.join(SHOP, "sig")]), "Shop::Cart", root: "Shop")
    impls = %w[a b].map { Sigmold::Impl.new(_1, File.join(SHOP, "lib/shop.rb"), root: "Shop", const: "Cart") }

    assert_empty Sigmold::Comparison.new(explorer, impls).run(runs: 300, seed: 2)
  end

  def test_pour_has_the_agent_write_the_file_again_from_the_mold
    require "sigmold/pour"
    Dir.mktmpdir do |out|
      rewrites = Dir.chdir(SHOP) do
        files = `git ls-files`.split("\n")
        agent = "grep -q 'Write it again' && test ! -e lib/shop.rb && ! grep -q '@lines' sig/shop.rbs && cp #{FIXTURES}/shop_rewrite.rb lib/shop.rb"
        Sigmold::Pour.run(file: "lib/shop.rb", sig: "sig/shop.rbs", agent:, out:, files:, times: 2,
                          test: "ruby -Ilib test/cart_test.rb")
      end

      assert_equal [[true, false], [true, false]], rewrites.map { [_1.written, _1.tests] }
    end
  end

def test_pour_lets_the_agent_declare_private_parts_and_nothing_public
  require "sigmold/pour"
  Dir.mktmpdir do |out|
    kept = Dir.chdir(SHOP) do
      files = `git ls-files`.split("\n")
      write = "cp #{FIXTURES}/shop_rewrite.rb lib/shop.rb && ruby -i -pe"
      private_part = %(#{write} '$_.sub!(/^  end\n/, %(\n    private\n\n    @kept: Integer\n  end\n)) if $. == 1 .. false' sig/shop.rbs)
      public_part = %(#{write} '$_.sub!(/^  end\n/, %(    def more: () -> Integer\n  end\n))' sig/shop.rbs)
      [private_part, public_part].map do |agent|
        Sigmold::Pour.run(file: "lib/shop.rb", sig: "sig/shop.rbs", agent:, out: File.join(out, agent.size.to_s), files:, times: 1).first.kept
      end
    end

    assert_equal [true, false], kept
  end
end

def test_the_explorer_gives_blocks_trailing_arguments_and_leaves_out_outside_types
    require "sigmold/explore"
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "bag.rbs"), <<~RBS)
        module Bag
          class Box
            def each: () { (Integer) -> void } -> void
            def put: (Integer, ?Integer, String) -> void
            def take: (Bagel::Roll) -> void
          end
        end
        module Bagel
          class Roll
          end
        end
      RBS
      explorer = Sigmold::Explore.new(Sigmold::Signature.new([dir]), "Bag::Box", root: "Bag", length: 20..20)
      calls = explorer.plan(Random.new(1)).drop(1)

      assert_equal ["Bag::Box#take"], explorer.skipped
      assert_equal %i[each put], calls.map(&:first).uniq.sort
      assert calls.select { _1[0] == :each }.all? { _1[3][0, 2] == [:block, nil] }
      assert calls.any? { _1[3] && _1[3][2] }, "a block sometimes calls back into the object"
      assert calls.select { _1[0] == :put }.all? { _1[1].size == 2 && _1[1].last.is_a?(String) }
    end
  end

  def test_the_report_reads_as_ruby_calls_and_the_outcome_that_parts
    require "sigmold/explore"
    explorer = Sigmold::Explore.new(Sigmold::Signature.new([File.join(SHOP, "sig")]), "Shop::Cart", root: "Shop")
    impls = [["original", File.join(SHOP, "lib/shop.rb")], ["rewrite", File.join(FIXTURES, "shop_rewrite.rb")]]
            .map { Sigmold::Impl.new(_1, _2, root: "Shop", const: "Cart") }
    found = Sigmold::Comparison.new(explorer, impls).run(runs: 300, seed: 1)
    text = Sigmold.report(found.slice("add -> raises ArgumentError: original | rewrite"), impls, runs: 300, explorer:)

    assert_includes text, "     cart = Shop::Cart.new\n     cart.add(Shop::Item.new("
    assert_includes text, "   original: raises ArgumentError\n   rewrite: returns itself\n"
    # Each answer comes with the test that makes it the contract.
    assert_match(/^     like original:\n       cart = Shop::Cart.new\n       assert_raises\(ArgumentError\) \{ cart.add\(/, text)
    assert_includes text, "   To leave it free, write this above the class in sig/:\n     %a{sigmold:free: add -> raises ArgumentError}\n"
  end

  def test_the_explorer_calls_a_module_and_compares_returned_objects_by_their_readers
    require "sigmold/explore"
    dir = File.join(FIXTURES, "greet")
    explorer = Sigmold::Explore.new(Sigmold::Signature.new([File.join(dir, "greet.rbs")]), "Greet", root: "Greet")
    impls = %w[a b].map { Sigmold::Impl.new(_1, File.join(dir, "#{_1}.rb"), root: "Greet", const: "") }
    found = Sigmold::Comparison.new(explorer, impls).run(runs: 300, seed: 1)

    assert_equal ["hello -> returns: a | b", "name_of -> returns: a | b"], found.keys.sort
    assert_equal ['Greet.hello("")'], explorer.describe(found["hello -> returns: a | b"].first.ops)
  end

  def test_the_signature_marks_a_step_free_on_the_method_or_above_the_module
    require "sigmold/explore"
    dir = File.join(FIXTURES, "greet")
    impls = %w[a b].map { Sigmold::Impl.new(_1, File.join(dir, "#{_1}.rb"), root: "Greet", const: "") }
    rbs = File.read(File.join(dir, "greet.rbs"))
    {
      rbs.sub("  def self.hello:", "  %a{sigmold:free: returns} def self.hello:") => ["name_of -> returns: a | b"],
      rbs.sub("module Greet", "%a{sigmold:free: name_of -> returns}\nmodule Greet") => ["hello -> returns: a | b"]
    }.each do |text, left|
      Dir.mktmpdir do |sig|
        File.write(File.join(sig, "greet.rbs"), text)
        explorer = Sigmold::Explore.new(Sigmold::Signature.new([sig]), "Greet", root: "Greet")
        found = Sigmold::Comparison.new(explorer, impls, free: explorer.free).run(runs: 300, seed: 1)

        assert_equal left, found.keys
      end
    end
  end

  def test_pour_hides_the_file_however_its_path_is_written
    require "sigmold/pour"
    Dir.mktmpdir do |out|
      rewrites = Dir.chdir(SHOP) do
        Sigmold::Pour.run(file: "./lib/shop.rb", sig: "sig/shop.rbs", agent: "true", out:, files: `git ls-files`.split("\n"), times: 1)
      end

      assert_equal [false], rewrites.map(&:written)
    end
  end

  def test_check_passes_a_poured_mold_and_fails_one_with_holes
    require "sigmold/check"
    out = StringIO.new

    assert Dir.chdir(SHOP) { Sigmold::Check.run(out) }, out.string
    assert_equal ["== holes: ok", "== strict: ok", "== surface: ok", "== calls: ok"], out.string.lines.grep(/^==/).map(&:chomp)
  end
end
