# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"

module Sigmold
  # Lists the holes of a project, each with the type it must become and the
  # local variables in scope there, as Steep infers them. It reads Steep's
  # own type check service, which is not a public API, so this file is the
  # one place that touches it.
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
      require "steep"
      steep = Object.const_get(:Steep) #: untyped
      steepfile = Pathname(File.expand_path("Steepfile", root))
      project = steep::Project.new(steepfile_path: steepfile)
      steep::Project::DSL.parse(project, steepfile.read, filename: steepfile.to_s)
      service = steep::Services::TypeCheckService.new(project: project)
      changes = {} #: Hash[Pathname, untyped]
      # A Steepfile may name a signature folder outside the project, such as
      # a gem's own sig/ beside an example, so the folders come from it.
      dirs = project.targets.flat_map { [*_1.source_pattern.prefixes, *_1.signature_pattern.prefixes] }.uniq
      dirs.flat_map { |dir| Dir.glob(File.join(dir, "**/*.{rb,rbs}"), base: root) }.uniq.each do |file|
        path = Pathname(file)
        next unless project.targets.any? { _1.possible_source_file?(path) || _1.possible_signature_file?(path) }

        changes[path] = [steep::Services::ContentChange.string(File.read(File.join(root, file)))]
      end
      service.update(changes: changes)
      changes.keys.select { _1.extname == ".rb" }.sort.flat_map do |path|
        target = project.target_for_source_path(path) or next []
        service.typecheck_source(path: path, target: target)
        typing = service.source_files.fetch(path).typing or next []
        in_file(service, target, path, typing, File.read(File.join(root, path.to_s)))
      end
    end

    # @rbs return: Array[Found]
    def self.in_file(service, target, path, typing, text) #: Array[Found]
      calls = [] #: Array[untyped]
      walk = ->(node) do
        next unless node.is_a?(Object.const_get(:Parser)::AST::Node)

        calls << node if hole_call?(node)
        node.children.each { walk.(_1) }
      end
      walk.(typing.source.node)
      calls.map do |node|
        range = node.location.expression
        wanted = typing.errors.select { |e| e.respond_to?(:expected) && covers?(e, range) }
                       .min_by { _1.node.location.expression.size }
        context = context_at(service, target, path, text, range.begin_pos)
        Found.new(
          path: path.to_s, line: range.line,
          name: node.children[2]&.children&.first.to_s,
          wanted: wanted&.expected&.to_s,
          locals: context ? context.type_env.local_variable_types.to_h { |k, v| [k.to_s, v[0].to_s] } : {},
          self_type: context&.self_type.to_s
        )
      end
    end

    # `Sigmold.hole(...)` or a bare `hole(...)`.
    def self.hole_call?(node) #: bool
      return false unless node.type == :send && node.children[1] == :hole

      receiver = node.children[0]
      receiver.nil? || (receiver.type == :const && receiver.children[1] == :Sigmold)
    end

    def self.covers?(error, range) #: bool
      node = error.respond_to?(:node) && error.node or return false
      outer = node.location.expression
      outer.begin_pos <= range.begin_pos && range.end_pos <= outer.end_pos
    end

    # The type environment at one position, as the editor's hover sees it.
    def self.context_at(service, target, path, text, position) #: untyped
      steep = Object.const_get(:Steep) #: untyped
      subtyping = service.signature_services.fetch(target.name).current_subtyping or return nil
      source = steep::Source.parse(text, path: path, factory: subtyping.factory)
      resolver = Object.const_get(:RBS)::Resolver::ConstantResolver.new(builder: subtyping.factory.definition_builder)
      steep::Services::TypeCheckService.type_check(source: source, subtyping: subtyping, constant_resolver: resolver, cursor: position)
                                       .cursor_context.context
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
end
