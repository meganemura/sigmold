# frozen_string_literal: true
# rbs_inline: enabled

require "pathname"

module Sigmold
  # Reads the public surface of a namespace from its RBS files: the methods a
  # reader of sig/ sees, each with its method types. `surface`, `calls`,
  # `strict`, and the explorer that `gaps` builds all start from this one
  # reading, so they agree on what "declared" means. It loads the `rbs` gem
  # when called, because sigmold has no runtime dependency.
  class Signature
    # One public method a signature declares. +id+ is `A::B#name` for an
    # instance method and `A::B.name` for a singleton method.
    Entry = Data.define(
      :id,          #: String
      :owner,       #: String
      :name,        #: Symbol
      :singleton,   #: bool
      :types,       #: Array[untyped]
      :annotations, #: Array[String]
      :location     #: String?
    )

    attr_reader :env #: untyped
    attr_reader :builder #: untyped
    # @rbs @dirs: Array[String]

    # @rbs dirs: Array[String]
    # @rbs libraries: Array[String]
    def initialize(dirs, libraries: []) #: void
      require "rbs"
      require "yaml"
      rbs = Object.const_get(:RBS) #: untyped
      loader = rbs::EnvironmentLoader.new
      libraries.each { loader.add(library: _1, version: nil) }
      dirs.each do |dir|
        loader.add(path: Pathname(dir))
        # RBS follows a gem's manifest when loading by name. Local
        # signature directories are loaded by path, even inside a gem.
        manifest = File.join(dir, "manifest.yaml")
        next unless File.file?(manifest)

        dependencies = YAML.safe_load_file(manifest)&.fetch("dependencies", nil)
        dependencies&.each { |dep| loader.add(library: dep.fetch("name"), version: nil) }
      end
      @dirs = dirs
      @env = rbs::Environment.from_loader(loader).resolve_type_names
      @builder = rbs::DefinitionBuilder.new(env: @env)
    end

    # The modules and classes the signatures declare under +namespace+,
    # the namespace included, as names without the leading `::`.
    #
    # @rbs namespace: String
    # @rbs return: Array[String]
    def modules(namespace)
      @env.class_decls.keys.map { _1.to_s.delete_prefix("::") }
          .select { _1 == namespace || _1.start_with?("#{namespace}::") }.sort
    end

    # The modules and classes declared in the given folders themselves, not
    # in the core library the loader adds.
    #
    # @rbs return: Array[String]
    def own_modules
      dirs = @dirs.map { File.expand_path(_1) }
      @env.class_decls.filter_map do |name, entry|
        files = decls(entry).map { _1.location&.buffer&.name.to_s }
        name.to_s.delete_prefix("::") if files.any? { |f| dirs.any? { File.expand_path(f).start_with?("#{_1}/") } }
      end.sort
    end

    # Whether a method is declared in the given folders, not in the core
    # library a project's signature reopens.
    #
    # @rbs entry: Entry
    def own?(entry) #: bool
      own_file?(entry.location.to_s.sub(/:\d+\z/, ""))
    end

    # An override can use an inherited contract. Look up the method on
    # the child so a private declaration between the two takes precedence.
    #: (String owner, Symbol method, singleton: bool) -> bool
    def inherited_public?(owner, method, singleton:)
      !inherited_id(owner, method, singleton:).nil?
    end

    # The declaration that covers this call. A module extended by a class
    # declares its methods on the instance side of the module.
    #: (String owner, Symbol method, singleton: bool) -> String?
    def inherited_id(owner, method, singleton:)
      name = type_name(owner)
      return unless @env.class_decls.key?(name)

      definition = singleton ? @builder.build_singleton(name) : @builder.build_instance(name)
      entry = definition.methods[method]
      return unless entry&.public? && entry.defined_in != name

      source = entry.defs.find { own_file?(_1.type.location&.buffer&.name.to_s) }
      return unless source

      mark = singleton && source.member.kind != :instance ? "." : "#"
      "#{entry.defined_in.to_s.delete_prefix("::")}#{mark}#{method}"
    end

    # The annotations written above a class or module, in every file
    # that opens it.
    #
    # @rbs name: String
    # @rbs return: Array[String]
    def annotations_of(name)
      decls(@env.class_decls.fetch(type_name(name))).flat_map { _1.annotations.map(&:string) }
    end

    # @rbs name: String
    def class_named?(name) #: bool
      class?(@env.class_decls.fetch(type_name(name)))
    end

    # @rbs name: String
    def declared?(name) #: bool
      @env.class_decls.key?(type_name(name))
    end

    # Every public method declared under +namespace+. `new` counts as
    # declared unless the signature makes it private, because every class
    # answers it.
    #
    # @rbs namespace: String
    # @rbs return: Array[Entry]
    def surface(namespace)
      modules(namespace).flat_map { entries(_1) }
    end

    # @rbs owner: String
    # @rbs return: Array[Entry]
    def entries(owner)
      name = type_name(owner)
      kind = @env.class_decls.fetch(name)
      sides = [[false, @builder.build_instance(name)], [true, @builder.build_singleton(name)]]
      sides.flat_map do |singleton, definition|
        definition.methods.filter_map do |method, m|
          next unless m.public?
          next unless m.defined_in == name || (singleton && method == :new && class?(kind))

          Entry.new(
            id: "#{owner}#{singleton ? '.' : '#'}#{method}", owner:, name: method, singleton:,
            types: m.method_types, annotations: m.annotations.map(&:string),
            location: m.defs.first&.type&.location&.then { "#{_1.buffer.name}:#{_1.start_line}" }
          )
        end
      end
    end

    # Methods the signature declares private, under the same ids.
    #
    # @rbs namespace: String
    # @rbs return: Array[String]
    def private_ids(namespace)
      modules(namespace).flat_map do |owner|
        name = type_name(owner)
        [["#", @builder.build_instance(name)], [".", @builder.build_singleton(name)]].flat_map do |mark, definition|
          definition.methods.filter_map { |method, m| "#{owner}#{mark}#{method}" if !m.public? && m.defined_in == name }
        end
      end
    end

    private

    #: (String file) -> bool
    def own_file?(file)
      return false if file.empty?

      @dirs.any? { |dir| (full = File.expand_path(dir)) == File.expand_path(file) || File.expand_path(file).start_with?("#{full}/") }
    end

    # @rbs name: String
    # @rbs return: untyped
    def type_name(name)
      # Ruby 3.3 ships RBS 3.4, before TypeName.parse was available.
      Object.const_get(:RBS)::Namespace.parse("::#{name}").to_type_name
    end

    # @rbs entry: untyped
    # @rbs return: Array[untyped]
    def decls(entry)
      entry.respond_to?(:each_decl) ? entry.each_decl.to_a : entry.decls.map(&:decl) # rbs 3 keeps them in decls
    end

    # @rbs kind: untyped
    def class?(kind) #: bool
      kind.class.name.to_s.end_with?("ClassEntry")
    end
  end
end
