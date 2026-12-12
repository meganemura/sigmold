# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"

module Sigmold
  # Type checks a project the way its Steepfile says and hands back each
  # Ruby file's typing. It drives Steep's type check service, which is not a
  # public API, so this file is the one place that touches it.
  class Typecheck
    # @rbs @files: Array[Pathname]
    # @rbs @sources: Array[Checked]?
    # @rbs @steep: untyped

    # One Ruby file Steep checked: its typing, and every diagnostic at every
    # level. A Steepfile may hide a diagnostic as a hint; sigmold still sees it.
    Checked = Data.define(
      :path,   #: String
      :text,   #: String
      :typing, #: untyped
      :target  #: untyped
    )

    attr_reader :root #: String
    attr_reader :project #: untyped
    attr_reader :service #: untyped

    # @rbs root: String
    def initialize(root) #: void
      require "steep"
      @root = root
      @steep = Object.const_get(:Steep) #: untyped
      steepfile = Pathname(File.expand_path("Steepfile", root))
      @project = @steep::Project.new(steepfile_path: steepfile)
      @steep::Project::DSL.parse(@project, steepfile.read, filename: steepfile.to_s)
      @service = @steep::Services::TypeCheckService.new(project: @project)
      @service.update(changes: changes)
    end

    # The Ruby files the Steepfile checks.
    #
    # @rbs return: Array[Checked]
    def sources
      @sources ||= @files.select { _1.extname == ".rb" }.sort.filter_map do |path|
        target = @project.target_for_source_path(path) or next
        @service.typecheck_source(path: path, target: target)
        typing = @service.source_files.fetch(path).typing or next
        Checked.new(path: path.to_s, text: File.read(File.expand_path(path.to_s, @root)), typing:, target:)
      end
    end

    # The signature folders the Steepfile names, relative to the root.
    #
    # @rbs return: Array[String]
    def signature_dirs
      @project.targets.flat_map { _1.signature_pattern.prefixes }.uniq
    end

    # The Ruby folders the Steepfile checks, relative to the root.
    #
    # @rbs return: Array[String]
    def source_dirs
      @project.targets.flat_map { _1.source_pattern.prefixes }.uniq
    end

    # The type environment at one position, as the editor's hover sees it.
    #
    # @rbs checked: Checked
    # @rbs position: Integer
    # @rbs return: untyped
    def context_at(checked, position)
      subtyping = @service.signature_services.fetch(checked.target.name).current_subtyping or return nil
      source = @steep::Source.parse(checked.text, path: Pathname(checked.path), factory: subtyping.factory)
      resolver = Object.const_get(:RBS)::Resolver::ConstantResolver.new(builder: subtyping.factory.definition_builder)
      @steep::Services::TypeCheckService.type_check(source:, subtyping:, constant_resolver: resolver, cursor: position)
                                        .cursor_context.context
    end

    private

    # A Steepfile may name a signature folder outside the project, such as a
    # gem's own sig/ beside an example, so the folders come from it.
    #
    # @rbs return: Hash[Pathname, untyped]
    def changes
      dirs = (source_dirs + signature_dirs).uniq
      @files = dirs.flat_map { |dir| File.file?(File.expand_path(dir, @root)) ? [dir] : Dir.glob(File.join(dir, "**/*.{rb,rbs}"), base: @root) }.uniq.map { Pathname(_1) }
                   .select { |path| @project.targets.any? { _1.possible_source_file?(path) || _1.possible_signature_file?(path) } }
      @files.to_h { [_1, [@steep::Services::ContentChange.string(File.read(File.expand_path(_1.to_s, @root)))]] }
    end
  end
end
