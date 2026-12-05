# frozen_string_literal: true
# rbs_inline: enabled

require_relative "typecheck"

module Sigmold
  # Lists the holes of a project, each with the type it must become and the
  # local variables in scope there, as Steep infers them.
  module Holes
    Found = Data.define(
      :path,    #: String
      :line,    #: Integer
      :name,    #: String
      :wanted,  #: String?
      :locals,  #: Hash[String, String]
      :self_type #: String
    )

    # @rbs root: String
    # @rbs return: Array[Found]
    def self.find(root)
      within(Typecheck.new(root))
    end

    # @rbs check: Typecheck
    # @rbs return: Array[Found]
    def self.within(check)
      check.sources.flat_map do |checked|
        Nodes.each(checked.typing.source.node).select { hole_call?(_1) }.map do |node|
          range = node.location.expression
          wanted = checked.typing.errors.select { |e| e.respond_to?(:expected) && covers?(e, range) }
                          .min_by { _1.node.location.expression.size }
          context = check.context_at(checked, range.begin_pos)
          Found.new(
            path: checked.path, line: range.line,
            name: node.children[2]&.children&.first.to_s,
            wanted: wanted&.expected&.to_s,
            locals: context ? context.type_env.local_variable_types.to_h { |k, v| [k.to_s, v[0].to_s] } : {},
            self_type: context&.self_type.to_s
          )
        end
      end
    end

    # `Sigmold.hole(...)` or a bare `hole(...)`.
    #
    # @rbs node: untyped
    def self.hole_call?(node) #: bool
      return false unless node.type == :send && node.children[1] == :hole

      receiver = node.children[0]
      receiver.nil? || (receiver.type == :const && receiver.children[1] == :Sigmold)
    end

    # @rbs error: untyped
    # @rbs range: untyped
    def self.covers?(error, range) #: bool
      node = error.respond_to?(:node) && error.node or return false
      outer = node.location.expression
      outer.begin_pos <= range.begin_pos && range.end_pos <= outer.end_pos
    end

    # @rbs found: Array[Found]
    # @rbs return: String
    def self.report(found)
      return "no holes\n" if found.empty?

      found.map do |f|
        locals = f.locals.map { "#{_1}: #{_2}" }.join(", ")
        "#{f.path}:#{f.line} ?#{f.name}\n  wanted: #{f.wanted || '(Steep names no type here)'}\n  in scope: #{locals.empty? ? '(none)' : locals}\n  self: #{f.self_type}\n"
      end.join
    end
  end

  # Walks a Parser AST, which Steep's typing holds.
  module Nodes
    # @rbs node: untyped
    # @rbs return: Array[untyped]
    def self.each(node)
      return [] unless node.respond_to?(:children) && node.respond_to?(:type)

      [node, *node.children.flat_map { each(_1) }]
    end
  end
end
