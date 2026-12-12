# frozen_string_literal: true
# rbs_inline: enabled

require "tmpdir"
require_relative "signature"

module Sigmold
  # Runs the tests with a recorder and compares what they call with what the
  # signature declares. A test that calls past sig/ pins a method a reader
  # of sig/ cannot see, and a rewrite from sig/ cannot know. A declared
  # method no test calls is shape the tests leave open.
  module Calls
    Gap = Data.define(
      :id,    #: String
      :where, #: :outside_sig | :untested
      :at     #: String?
    )

    # Owners mark a declared method that tests need not call with this
    # annotation, such as an `inspect` kept for people.
    ALLOW = "sigmold:untested"

    # Runs +command+ with the recorder loaded and returns what it called.
    # rbs-inline drops the type of `# @rbs out:`, so the method type is whole.
    #
    # @rbs (String namespace, Array[String] command, ?from: String, ?out: (String | IO)?) -> [Hash[String, String], Process::Status]
    def self.record(namespace, command, from: "test", out: nil)
      Dir.mktmpdir("sigmold-calls") do |dir|
        recorder = File.expand_path("calls_recorder.rb", File.dirname(__FILE__))
        env = {
          "SIGMOLD_CALLS_NAMESPACE" => namespace, "SIGMOLD_CALLS_OUT" => dir,
          "SIGMOLD_CALLS_FROM" => File.expand_path(from),
          "RUBYOPT" => [ENV["RUBYOPT"], "-r#{recorder}"].compact.join(" ")
        }
        out ? system(env, *command, out:, err: out) : system(env, *command)
        status = $? or raise "no status for the test process"
        seen = {} #: Hash[String, String]
        Dir.glob(File.join(dir, "*.tsv")).each do |file|
          File.readlines(file, chomp: true).each { |line| id, at = line.split("\t", 2); seen[id.to_s] ||= at.to_s }
        end
        [seen, status]
      end
    end

    # A process killed by a signal has no exit code.
    # @rbs status: Process::Status
    # @rbs return: String
    def self.termination(status)
      if (code = status.exitstatus)
        "exit #{code}"
      elsif (signal = status.termsig)
        "signal #{signal}"
      else
        "unknown status"
      end
    end

    # @rbs seen: Hash[String, String]
    # @rbs signature: Signature
    # @rbs namespace: String
    # @rbs return: Array[Gap]
    def self.gaps(seen, signature, namespace)
      entries = signature.surface(namespace)
      declared = entries.map(&:id)
      # The recorder knows the class that ran the code. An override may
      # exercise a signature declared only by an ancestor.
      covered = seen.dup
      outside = (seen.keys - declared).sort.filter_map do |id|
        owner, mark, method = id.partition(/[.#]/)
        if (inherited = signature.inherited_id(owner, method.to_sym, singleton: mark == "."))
          covered[inherited] = seen.fetch(id)
          next
        end

        Gap.new(id:, where: :outside_sig, at: seen[id])
      end
      # A `new` the signature does not declare is the one every class has:
      # nothing to pin. Ruby 3.5 and later also make it without an event a
      # recorder can see.
      untested = entries.reject { covered.key?(_1.id) || _1.annotations.include?(ALLOW) || (_1.name == :new && !signature.own?(_1)) }
                        .map { Gap.new(id: _1.id, where: :untested, at: _1.location) }
      outside + untested.sort_by(&:id)
    end

    # @rbs gaps: Array[Gap]
    # @rbs return: String
    def self.report(gaps)
      return "calls: the tests call the signature and all of it\n" if gaps.empty?

      gaps.map do |gap|
        text = gap.where == :outside_sig ? "a test calls it and sig/ does not declare it public" : "sig/ declares it and no test calls it"
        "#{gap.id}: #{text} (#{gap.at})\n"
      end.join
    end
  end
end
