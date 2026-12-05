# frozen_string_literal: true
# rbs_inline: enabled

require_relative "typecheck"
require_relative "signature"
require_relative "holes"

module Sigmold
  # Finds the ways code can pass Steep without meeting its signature, so a
  # clean check means the types hold. A reviewer who reads only sig/ and the
  # tests relies on that.
  #
  # - Every Steep diagnostic counts, at any level. A Steepfile's defaults
  #   show `case/in` (UnsupportedSyntax) and a node Steep gave up on
  #   (UnexpectedError) only as hints, and their bodies go unchecked.
  # - A type comment that says `untyped`, or a `steep:ignore`, turns the
  #   check off where it stands.
  # - `untyped` in a public signature lets any value through. One the owner
  #   chose carries `%a{sigmold:untyped}`, so the choice is visible in sig/.
  #
  # A diagnostic on a hole belongs to `sigmold holes`, not here.
  module Strict
    Finding = Data.define(
      :path,    #: String
      :line,    #: Integer
      :rule,    #: String
      :message  #: String
    )

    ALLOW = "sigmold:untyped"

    # @rbs root: String
    # @rbs return: Array[Finding]
    def self.find(root)
      within(Typecheck.new(root))
    end

    # @rbs check: Typecheck
    # @rbs return: Array[Finding]
    def self.within(check)
      in_code = check.sources.flat_map { diagnostics(_1) + comments(_1) }
      dirs = check.signature_dirs.reject { _1.start_with?("..") }.map { File.join(check.root, _1) }
      (in_code + signatures(dirs, check.root)).sort_by { [_1.path, _1.line, _1.rule] }
    end

    # @rbs checked: Typecheck::Checked
    # @rbs return: Array[Finding]
    def self.diagnostics(checked)
      holes = Nodes.each(checked.typing.source.node).select { Holes.hole_call?(_1) }.map { _1.location.expression }
      checked.typing.errors.filter_map do |error|
        next if hole_made?(error, holes) || attribute?(error)

        location = error.location
        line = (location.respond_to?(:start_line) ? location.start_line : location&.line) || 1
        Finding.new(path: checked.path, line:, rule: error.class.name.to_s.split("::").last.to_s,
                    message: error.header_line.to_s)
      end
    end

    # A diagnostic belongs to a hole when it stands inside the hole call,
    # or when the value it judges is the hole itself: the body a hole ends,
    # an argument it fills, a method called on it. A diagnostic that only
    # encloses a hole, such as a body whose other branch has a wrong type,
    # still counts.
    #
    # @rbs error: untyped
    # @rbs holes: Array[untyped]
    def self.hole_made?(error, holes) #: bool
      node = error.respond_to?(:node) && error.node
      range = node && node.location.expression
      return true if range && holes.any? { |h| h.begin_pos <= range.begin_pos && range.end_pos <= h.end_pos }

      judged = %i[actual type].filter_map { error.respond_to?(_1) ? error.public_send(_1) : nil }
      judged.any? { _1.to_s == HOLE }
    end

    HOLE = "::Sigmold::Hole"

    ATTRIBUTES = { attr_reader: [""], attr_accessor: ["", "="], attr_writer: ["="] }.freeze #: Hash[Symbol, Array[String]]

    # Steep does not count `attr_reader :name` in Ruby as the method an RBS
    # `attr_reader name: T` declares, and says the method is missing.
    #
    # @rbs error: untyped
    def self.attribute?(error) #: bool
      return false unless error.class.name.to_s.end_with?("::MethodDefinitionMissing") && error.kind == :instance

      attributes(error.node).include?(error.missing_method.to_s)
    end

    # The methods the attr_ calls directly in a class body define, not
    # those of a class nested in it. Steep's own nodes, such as a type
    # assertion, sit among the parser's and are passed over.
    #
    # @rbs node: untyped
    # @rbs top: bool
    # @rbs return: Array[String]
    def self.attributes(node, top: true)
      return [] unless node.is_a?(Object.const_get("Parser::AST::Node")) && (top || !%i[class module sclass].include?(node.type))

      if node.type == :send && node.children[0].nil? && (suffixes = ATTRIBUTES[node.children[1]])
        names = node.children.drop(2).select { %i[sym str].include?(_1.type) }.map { _1.children[0].to_s }
        return names.product(suffixes).map(&:join)
      end
      node.children.flat_map { attributes(_1, top: false) }
    end

    # @rbs checked: Typecheck::Checked
    # @rbs return: Array[Finding]
    def self.comments(checked)
      require "prism"
      Prism.parse_comments(checked.text).filter_map do |comment|
        text = comment.slice
        line = comment.location.start_line
        if text.match?(/steep:ignore/)
          Finding.new(path: checked.path, line:, rule: "steep:ignore", message: "turns Steep off on this line")
        elsif text.match?(/\A#\s*(:|@rbs\b|@type\b).*\buntyped\b/)
          Finding.new(path: checked.path, line:, rule: "untyped comment", message: text.strip)
        end
      end
    end

    # @rbs dirs: Array[String]
    # @rbs root: String
    # @rbs return: Array[Finding]
    def self.signatures(dirs, root)
      return [] if dirs.empty?

      signature = Signature.new(dirs)
      signature.own_modules.flat_map { signature.entries(_1) }.select { signature.own?(_1) }.flat_map do |entry|
        next [] if entry.annotations.include?(ALLOW)

        loose = entry.types.map(&:to_s).grep(/\buntyped\b/)
        next [] if loose.empty?

        path, line = (entry.location || "?:1").split(":")
        [Finding.new(path: relative(path.to_s, root), line: line.to_i, rule: "untyped in sig",
                     message: "#{entry.id}: #{loose.join(' | ')} (mark it %a{#{ALLOW}} when it is meant)")]
      end
    end

    # @rbs path: String
    # @rbs root: String
    # @rbs return: String
    def self.relative(path, root)
      full = File.expand_path(path, root)
      base = File.expand_path(root)
      full.start_with?("#{base}/") ? full.delete_prefix("#{base}/") : path
    end

    # @rbs found: Array[Finding]
    # @rbs return: String
    def self.report(found)
      return "strict: nothing lets code past its types\n" if found.empty?

      found.map { "#{_1.path}:#{_1.line} [#{_1.rule}] #{_1.message}\n" }.join
    end
  end
end
