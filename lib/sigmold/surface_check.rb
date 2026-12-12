# frozen_string_literal: true
# rbs_inline: enabled

require_relative "signature"

module Sigmold
  # Compares the public methods a loaded namespace has with the public
  # methods its signatures declare, so a reader of sig/ sees every entry
  # point and only those. A method counts on the Ruby side only when its
  # source is under +lib+, which leaves out what Struct and Data define.
  module SurfaceCheck
    # A module can use these names for its own application methods.
    NAME_OF = Module.instance_method(:name) #: UnboundMethod
    CONSTANTS_OF = Module.instance_method(:constants) #: UnboundMethod
    CONSTANT_GET = Module.instance_method(:const_get) #: UnboundMethod

    Gap = Data.define(
      :method, #: String
      :where   #: :only_in_lib | :only_in_sig
    )

    # @rbs namespace: Module
    # @rbs sig: Array[String]
    # @rbs lib: String
    # @rbs libraries: Array[String]
    # @rbs return: Array[Gap]
    def self.gaps(namespace, sig:, lib:, libraries: [])
      signature = Signature.new(sig, libraries:)
      declared = signature.surface(NAME_OF.bind_call(namespace).to_s).group_by(&:owner)
      lib = File.expand_path(lib)
      modules(namespace).flat_map do |mod|
        owner = NAME_OF.bind_call(mod).to_s
        next [Gap.new(method: owner, where: :only_in_lib)] unless signature.declared?(owner)

        mine = declared.fetch(owner, [])
        sides = [["#", mod, mine.reject(&:singleton)], [".", mod.singleton_class, mine.select(&:singleton)]] #: Array[[String, Module, Array[Signature::Entry]]]
        sides.flat_map do |mark, side, entries|
          ruby = side.public_instance_methods(false).select { (side.instance_method(_1).source_location&.first || "").start_with?(lib) }
          names = entries.map(&:name)
          hidden = names.select { side.private_method_defined?(_1) || side.protected_method_defined?(_1) }
          missing = (ruby - names - [:initialize]).reject { signature.inherited_public?(owner, _1, singleton: mark == ".") }
          missing.map { Gap.new(method: "#{owner}#{mark}#{_1}", where: :only_in_lib) } +
            hidden.map { Gap.new(method: "#{owner}#{mark}#{_1}", where: :only_in_sig) }
        end
      end
    end

    # @rbs gaps: Array[Gap]
    # @rbs return: String
    def self.report(gaps)
      return "surface: sig/ shows every public method and only those\n" if gaps.empty?

      gaps.map { "#{_1.method}: #{_1.where == :only_in_lib ? 'public in lib/, not in sig/' : 'public in sig/, private in lib/'}\n" }.join
    end

    # @rbs mod: Module
    # @rbs return: Array[Module]
    def self.modules(mod, seen = Set.new) #: Array[Module]
      return [] if seen.include?(mod)

      seen << mod
      names = CONSTANTS_OF.bind_call(mod, false) #: Array[Symbol]
      inner = names.filter_map { CONSTANT_GET.bind_call(mod, _1, false) rescue nil }.grep(Module) #: Array[Module]
      prefix = "#{NAME_OF.bind_call(mod)}::"
      [mod, *inner.select { NAME_OF.bind_call(_1)&.start_with?(prefix) }.flat_map { modules(_1, seen) }]
    end
  end
end
