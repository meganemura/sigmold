# frozen_string_literal: true
# rbs_inline: enabled

require "yaml"
require_relative "typecheck"
require_relative "holes"
require_relative "strict"
require_relative "surface_check"
require_relative "calls"

module Sigmold
  # Runs every check of the mold in one go, as `sigmold.yml` in the current
  # folder describes the project:
  #
  #   namespace: Shop                     # the module sig/ shapes
  #   require: shop                       # what loads it, from lib/
  #   sig: [sig]                          # the signature folders
  #   test: ruby -Ilib test/cart_test.rb  # what runs its tests
  #
  # A project passes when no hole is left, nothing lets the code past its
  # types, sig/ shows the real surface, and the tests pass, call that
  # surface, and call all of it. `gaps` and `pour` stay apart: they need
  # rewrites.
  module Check
    FILE = "sigmold.yml"

    # The command passes $stdout and the tests a StringIO. rbs-inline reads
    # `out` in `# @rbs out:` as a keyword and drops the type, so the whole
    # method type is written here.
    # @rbs (IO | StringIO out) -> bool
    def self.run(out)
      config = File.exist?(FILE) ? YAML.safe_load_file(FILE) : {} #: Hash[String, untyped]
      namespace = config["namespace"] or raise ArgumentError, "#{FILE}: name the namespace"
      sig = Array(config.fetch("sig", "sig"))
      typecheck = Typecheck.new(".")
      results = [
        section(out, "holes") { Holes.within(typecheck).then { [_1.empty?, Holes.report(_1)] } },
        section(out, "strict") { Strict.within(typecheck).then { [_1.empty?, Strict.report(_1)] } },
        section(out, "surface") { surface(namespace, config["require"], sig) },
        section(out, "calls") { calls(namespace, config["test"], sig) }
      ]
      results.all?
    end

    # @rbs (IO | StringIO out, String name) { () -> [bool, String] } -> bool
    def self.section(out, name)
      ok, text = yield
      out.puts "== #{name}: #{ok ? 'ok' : 'found'}"
      out.print text
      ok
    end

    # @rbs namespace: String
    # @rbs feature: String?
    # @rbs sig: Array[String]
    # @rbs return: [bool, String]
    def self.surface(namespace, feature, sig)
      $LOAD_PATH.unshift(File.expand_path("lib"))
      require(feature || namespace.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase)
      found = SurfaceCheck.gaps(Object.const_get(namespace), sig:, lib: "lib")
      [found.empty?, SurfaceCheck.report(found)]
    end

    # @rbs namespace: String
    # @rbs test: String?
    # @rbs sig: Array[String]
    # @rbs return: [bool, String]
    def self.calls(namespace, test, sig)
      return [false, "#{FILE} names no test command, so nothing shows the tests stay on sig/\n"] unless test

      seen, status = Calls.record(namespace, ["sh", "-c", test], out: File::NULL)
      passed = status.exitstatus == 0
      note = passed ? "" : "the tests failed (#{Calls.termination(status)})\n"
      return [false, "#{note}the tests called nothing in #{namespace}\n"] if seen.empty?

      found = Calls.gaps(seen, Signature.new(sig), namespace)
      [found.empty? && passed, note + Calls.report(found)]
    end
  end
end
