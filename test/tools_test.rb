# frozen_string_literal: true

require "minitest/autorun"
require "sigmold"

class ToolsTest < Minitest::Test
  ROOT = File.expand_path("..", __dir__)

  def test_surface_and_calls_load_each_named_rbs_library
    require "open3"
    require "tmpdir"
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        %w[lib sig test].each { Dir.mkdir(_1) }
        File.write("lib/catalog.rb", "module Catalog\n  def self.files(days) = []\nend\n")
        File.write("sig/catalog.rbs", "module Catalog\n  def self.files: (Array[Date]) -> Array[Pathname]\nend\n")
        File.write("test/read.rb", "require 'catalog'\nCatalog.files([])\n")
        cli = File.join(ROOT, "exe/sigmold")
        args = %w[Catalog --library date --library pathname]
        output, status = Open3.capture2e(RbConfig.ruby, cli, "surface", *args)
        assert status.success?, output
        assert_includes output, "surface: sig/ shows every public method"
        output, status = Open3.capture2e(RbConfig.ruby, cli, "calls", *args, "--", RbConfig.ruby, "-Ilib", "test/read.rb")
        assert status.success?, output
        assert_includes output, "calls: the tests call the signature and all of it"

        File.open("test/read.rb", "a") { _1.puts "exit 7" }
        output, status = Open3.capture2e(RbConfig.ruby, cli, "calls", *args, "--", RbConfig.ruby, "-Ilib", "test/read.rb")
        assert_equal 1, status.exitstatus, output
        assert_includes output, "the tests failed (exit 7)"
        assert_includes output, "calls: the tests call the signature and all of it"
      end
    end
  end

  def test_calls_reports_the_signal_when_the_test_process_dies
    require "open3"
    require "sigmold/check"
    cli = File.join(ROOT, "exe/sigmold")
    output, status = Open3.capture2e(RbConfig.ruby, cli, "calls", "Shop", "--", RbConfig.ruby, "-e", 'Process.kill("KILL", Process.pid)')
    assert_equal 1, status.exitstatus
    assert_includes output, "the tests called nothing in Shop (signal #{Signal.list.fetch('KILL')})"
    ok, report = Sigmold::Check.calls("Shop", "kill -KILL $$", ["sig"])
    refute ok
    assert_includes report, "the tests failed (signal #{Signal.list.fetch('KILL')})"
  end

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

    assert_equal [["Shelf.extra", :only_in_lib], ["Shelf.helper", :only_in_sig],
                  ["Shelf::Child#added", :only_in_lib], ["Shelf::Child#secret", :only_in_lib], ["Shelf::Label.print", :only_in_lib]],
                 gaps.map { [_1.method, _1.where] }.sort
  end

  def test_review_shows_the_public_signature_and_the_tests_and_only_names_the_rest
    require "sigmold/review"
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        write = ->(path, text) { FileUtils.mkdir_p(File.dirname(path)); File.write(path, text) }
        system("git init -q . && git config user.email t@example.com && git config user.name t", exception: true)
        write.("sig/a.rbs", "class A\n  def go: () -> Integer\nend\n")
        write.("lib/a.rb", "class A\n  def go = 1\nend\n")
        write.("test/a_test.rb", "# go\n")
        system("git add -A && git commit -qm one", exception: true)
        write.("sig/a.rbs", "class A\n  # Never below zero.\n  def go: () -> Integer\n  def b: () -> B\n\n  private\n\n  @n: Integer\n  def c: () -> C\nend\nclass B\nend\nclass C\nend\n")
        write.("lib/a.rb", "class A\n  def go = @n = 1\nend\n")
        write.("test/a_test.rb", "# go\n# not below zero\n")

        report = Sigmold::Review.report(base: "HEAD")

        assert_includes report, "+  # Never below zero.\n"
        refute_includes report, "@n: Integer"
        assert_includes report, "== what the public sig/ names\n+ A -> B\n\n=="
        assert_includes report, "+# not below zero\n"
        assert_match(/^== not for review.*\nlib\/a\.rb: changed\n\z/, report)
      end
    end
  end

  def test_deps_lists_what_each_public_signature_names_and_its_cycles
    require "sigmold/deps"
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "a.rbs"), <<~RBS)
        class A
          def b: (Array[B]) -> void
          def self.c: () -> C?
        end
        class B
          def a: () { (A) -> void } -> void
        end
        class C
          private def a: () -> A
        end
      RBS
      edges = Sigmold::Deps.edges(Sigmold::Signature.new([dir]))

      assert_equal({ "A" => %w[B C], "B" => ["A"], "C" => [] }, edges.transform_values(&:sort))
      assert_equal "A -> B, C\nB -> A\nC -> (nothing)\ncycle: A -> B -> A\n", Sigmold::Deps.report(edges)
    end
  end

  def test_a_hole_raises_and_absurd_refuses_the_case_it_rules_out
    assert_raises(NotImplementedError) { Sigmold.hole("x") }
    error = assert_raises(ArgumentError) { Sigmold.absurd(:green) }
    assert_equal "sigmold: a case the signature rules out was reached: :green", error.message
  end
end
