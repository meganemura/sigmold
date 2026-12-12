# frozen_string_literal: true
# rbs_inline: enabled

require_relative "signature"

module Sigmold
  # Reads which classes each class's public signature names, the way a
  # reader of C++ headers read the includes. A class that names another in
  # its public methods depends on it; a cycle means neither can be read,
  # tested, or poured alone.
  module Deps
    # Each module or class the signatures declare, with the others of
    # those signatures that its public methods name.
    #
    # @rbs signature: Signature
    # @rbs return: Hash[String, Array[String]]
    def self.edges(signature)
      own = signature.own_modules
      own.to_h do |owner|
        named = signature.entries(owner).flat_map { |e| e.types.flat_map { names(_1) } }
        [owner, (named.map { _1.delete_prefix("::") }.uniq & own) - [owner]]
      end
    end

    # @rbs node: untyped
    # @rbs return: Array[String]
    def self.names(node)
      own = node.respond_to?(:name) && node.name.respond_to?(:namespace) ? [node.name.to_s] : [] #: Array[String]
      inner = [] #: Array[untyped]
      node.each_type { inner << _1 } if node.respond_to?(:each_type)
      node.type.then { inner << _1 } if node.respond_to?(:type) && node.type && !node.respond_to?(:each_type)
      own + inner.flat_map { names(_1) }
    end

    # The cycles among +edges+, each from its smallest name.
    #
    # @rbs edges: Hash[String, Array[String]]
    # @rbs return: Array[Array[String]]
    def self.cycles(edges)
      found = [] #: Array[Array[String]]
      # @type var walk: ^(Array[String]) -> void
      walk = lambda do |path|
        edges.fetch(path.last, []).each do |nxt|
          if nxt == path.first then found << path
          elsif !path.include?(nxt) && nxt > path.first then walk.([*path, nxt])
          end
        end
      end
      edges.keys.sort.each { walk.([_1]) }
      found
    end

    # @rbs edges: Hash[String, Array[String]]
    # @rbs return: String
    def self.report(edges)
      lines = edges.sort.map { |owner, uses| "#{owner} -> #{uses.empty? ? '(nothing)' : uses.sort.join(', ')}" }
      lines += cycles(edges).map { "cycle: #{[*_1, _1.first].join(' -> ')}" }
      lines.join("\n") + "\n"
    end
  end
end
