# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "pathname"
require_relative "surface"

module Sigmold
  # Has an agent write a file again from the mold alone: the checkout
  # without the file, its signature cut to the public surface, and the
  # tests. Each copy is a rewrite `gaps` can compare with the original.
  module Pour
    Rewrite = Data.define(
      :label,   #: String
      :dir,     #: String
      :path,    #: String
      :written, #: bool
      :tests,   #: bool?
      :kept     #: bool
    )

    # Copies +files+ from the current folder into +into+, leaves +file+
    # out, and cuts +sig+ to its public surface.
    #
    # @rbs file: String
    # @rbs sig: String
    # @rbs into: String
    # @rbs files: Array[String]
    def self.hide(file, sig, into, files:) #: void
      raise ArgumentError, "#{into} exists" if File.exist?(into)

      file = clean(file)
      sig = clean(sig)

      FileUtils.mkdir_p(into)
      files.each do |f|
        next if clean(f) == file || !File.file?(f)

        FileUtils.mkdir_p(File.join(into, File.dirname(f)))
        FileUtils.cp(f, File.join(into, f))
      end
      FileUtils.mkdir_p(File.join(into, File.dirname(file))) # the agent writes the file where it was
      File.write(File.join(into, sig), Surface.public_only(File.read(sig)))
    end

    # Runs +agent+, a shell command, once per rewrite in a folder of its
    # own under +out+. The brief goes to its standard input and to
    # SIGMOLD_BRIEF. +test+, a shell command, runs after it in that folder.
    # rbs-inline drops the type of `# @rbs out:`, so the method type is whole.
    #
    # @rbs (file: String, sig: String, agent: String, out: String, files: Array[String], ?times: Integer, ?test: String?) -> Array[Rewrite]
    def self.run(file:, sig:, agent:, out:, files:, times: 2, test: nil)
      file = clean(file) # `./lib/x.rb` names the same file git lists as `lib/x.rb`
      sig = clean(sig)
      (1..times).map do |n|
        label = "rewrite#{n}"
        dir = File.join(out, label)
        hide(file, sig, dir, files:)
        brief = Surface.brief(file, sig, dir)
        IO.popen({ "SIGMOLD_BRIEF" => brief }, ["sh", "-c", agent], "w", chdir: dir) do |stdin|
          stdin.write(brief)
        rescue Errno::EPIPE
          nil # an agent that reads the brief from SIGMOLD_BRIEF may close its input
        end
        path = File.join(dir, file)
        written = File.file?(path)
        tests = test && written ? system("sh", "-c", test, chdir: dir, out: File::NULL, err: File::NULL) == true : nil
        # The agent may declare its private parts in the signature; the
        # public part is the mold and stays as it was.
        kept = Surface.public_only(File.read(File.join(dir, sig))) == Surface.public_only(File.read(sig))
        Rewrite.new(label:, dir:, path:, written:, tests:, kept:)
      end
    end

    # @rbs path: String
    # @rbs return: String
    def self.clean(path)
      Pathname(path).cleanpath.to_s
    end

    # @rbs rewrites: Array[Rewrite]
    # @rbs return: String
    def self.report(rewrites)
      rewrites.map do |r|
        state = if !r.written then "wrote nothing"
                elsif !r.kept then "changed the public signature"
                elsif r.tests.nil? then "written"
                else r.tests ? "written, tests pass" : "written, tests fail"
                end
        "#{r.label}: #{state} (#{r.path})\n"
      end.join
    end
  end
end
