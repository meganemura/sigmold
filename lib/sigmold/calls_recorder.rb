# frozen_string_literal: true
# rbs_inline: enabled

# Loaded with `-r` into a test process that `sigmold calls` starts. It
# records each method of one namespace that code under one folder calls,
# and writes the list when the process ends. It loads nothing else, so it
# changes no load order in the process it watches.
module Sigmold
  module CallsRecorder
    # A module may define its own .name with required arguments.
    NAME_OF = Module.instance_method(:name) #: UnboundMethod

    # rbs-inline drops the type of `# @rbs out:`, so the method type is whole.
    # @rbs (String namespace, String from, String out, String lib) -> void
    def self.start(namespace, from, out, lib)
      seen = {} #: Hash[String, String]
      owners = {} #: Hash[Module, String | false]
      helpers = {} #: Hash[String, bool]
      trace = TracePoint.new(:call, :c_call) do |tp|
        mod = tp.defined_class or next
        # `X.new` runs Class#new, and an `initialize` of X's own only when it
        # has one; the class itself is the receiver.
        made = tp.event == :c_call && tp.method_id == :new && mod == Class
        owner = if made then owner_name(tp.self, namespace)
                else owners.fetch(mod) { owners[mod] = owner_name(mod, namespace) }
                end
        next unless owner

        # A helper inside the namespace can itself be called from a test.
        # Keep following its calls into lib/, including a reopened class.
        helper = helpers.fetch(owner) { helpers[owner] = test_helper?(owner, from) }
        next if helper && !(tp.event == :call && tp.path && File.expand_path(tp.path).start_with?(lib))

        # For a Ruby method the first frame is the method itself; a C
        # method has no frame of its own. A call that comes through a
        # library, such as minitest's assert_operator, belongs to the code
        # that called the library, so frames outside the tests and lib/ are
        # passed over.
        # A recursive call usually comes straight from lib/. Building the
        # entire stack for each such call makes a deep draw quadratic.
        offset = tp.event == :call ? 2 : 1
        where = caller_locations(offset, 1)&.first
        unless (where&.absolute_path || where&.path)&.start_with?(from, lib)
          where = (caller_locations(offset + 1) || []).find do |at|
            (at.absolute_path || at.path)&.start_with?(from, lib)
          end
        end
        next unless where

        path = where.absolute_path || where.path
        next unless path&.start_with?(from)

        singleton = made ? true : mod.singleton_class?
        # method_id names the original definition, even when the test
        # chose a different public name through an alias.
        name = tp.callee_id || tp.method_id or next
        id = name == :initialize && !singleton ? "#{owner}.new" : "#{owner}#{singleton ? '.' : '#'}#{name}"
        seen[id] ||= "#{path.delete_prefix(Dir.pwd + '/')}:#{where.lineno}"
      end
      trace.enable
      at_exit do
        trace.disable
        File.write(File.join(out, "#{Process.pid}.tsv"), seen.map { "#{_1}\t#{_2}\n" }.join)
      end
    end

    # A C call such as Class#new has no Ruby definition to locate.
    #: (String owner, String from) -> bool
    def self.test_helper?(owner, from)
      path = Object.const_source_location(owner)&.first
      path ? File.expand_path(path).start_with?(from) : false
    rescue NameError
      # A removed constant can still have live instances.
      false
    end

    # The name of the module a method belongs to, when it is in the namespace.
    #
    # @rbs mod: Module
    # @rbs namespace: String
    # @rbs return: String | false
    def self.owner_name(mod, namespace)
      mod = mod.attached_object if mod.is_a?(Class) && mod.singleton_class?
      name = mod.is_a?(Module) ? NAME_OF.bind_call(mod).to_s : ""
      name == namespace || name.start_with?("#{namespace}::") ? name : false
    end
  end
end

if (namespace = ENV["SIGMOLD_CALLS_NAMESPACE"]) && (out = ENV["SIGMOLD_CALLS_OUT"])
  folder = ->(name, default) { File.join(File.expand_path(ENV.fetch(name, default)), "") }
  Sigmold::CallsRecorder.start(namespace, folder.("SIGMOLD_CALLS_FROM", "test"), out, folder.("SIGMOLD_CALLS_LIB", "lib"))
end
