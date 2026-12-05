# frozen_string_literal: true
# rbs_inline: enabled

require "fileutils"
require "tmpdir"
require_relative "surface"

module Sigmold
  # Shows what a person reviews between two commits: the public part of the
  # signatures and the tests. The code, and the private parts an agent
  # declared for it, are named but not shown, because `check` and `pour`
  # hold them to the mold.
  module Review
    # @rbs base: String
    # @rbs head: String? -- nil reads the working tree
    # @rbs sig: Array[String]
    # @rbs tests: Array[String]
    # @rbs lib: String
    # @rbs return: String
    def self.report(base:, head: nil, sig: ["sig"], tests: %w[test spec], lib: "lib")
      before_sig = files(base, sig)
      after_sig = files(head, sig)
      public_diff = diff(before_sig.transform_values { Surface.public_only(_1) }, after_sig.transform_values { Surface.public_only(_1) })
      tests_diff = diff(files(base, tests), files(head, tests))
      private_only = (before_sig.keys | after_sig.keys).select do |path|
        before_sig[path] != after_sig[path] &&
          Surface.public_only(before_sig[path].to_s) == Surface.public_only(after_sig[path].to_s)
      end
      code = changed(files(base, [lib]), files(head, [lib]))
      [
        "review #{base}..#{head || 'the working tree'}",
        section("sig/, the public part", public_diff),
        section("tests", tests_diff),
        section("what the public sig/ names", uses(before_sig, after_sig)),
        "== not for review (sigmold check holds them to the mold)",
        *private_only.sort.map { "#{_1}: only its private part changed" },
        *code.map { "#{_1}: changed" },
        ("nothing" if private_only.empty? && code.empty?)
      ].compact.join("\n") + "\n"
    end

    # The dependencies the public signatures name that came or went, as
    # `+ A -> B`, so a reviewer sees a new edge before the code that uses it.
    #
    # @rbs before: Hash[String, String]
    # @rbs after: Hash[String, String]
    # @rbs return: String
    def self.uses(before, after)
      require_relative "deps"
      old = edges(before)
      new = edges(after)
      gone = (old - new).map { "- #{_1}" }
      came = (new - old).map { "+ #{_1}" }
      [*gone, *came].map { "#{_1}\n" }.join
    end

    # @rbs sig: Hash[String, String]
    # @rbs return: Array[String]
    def self.edges(sig)
      return [] if sig.empty?

      Dir.mktmpdir("sigmold-review-sig") do |dir|
        sig.each { |path, text| File.write(File.join(dir, path.tr("/", "_")), Surface.public_only(text)) }
        Deps.edges(Signature.new([dir])).flat_map { |owner, uses| uses.map { "#{owner} -> #{_1}" } }.sort
      end
    end

    # @rbs title: String
    # @rbs text: String
    # @rbs return: String
    def self.section(title, text)
      "== #{title}\n#{text.empty? ? "no change\n" : text}"
    end

    # The text of each file under +dirs+ at +rev+, or in the working tree.
    #
    # @rbs rev: String?
    # @rbs dirs: Array[String]
    # @rbs return: Hash[String, String]
    def self.files(rev, dirs)
      if rev
        paths = git("ls-tree", "-r", "--name-only", rev, "--", *dirs).split("\n")
        paths.to_h { [_1, git("show", "#{rev}:#{_1}")] }
      else
        dirs.flat_map { Dir.glob(File.join(_1, "**/*")) }.select { File.file?(_1) }.sort.to_h { [_1, File.read(_1)] }
      end
    end

    # @rbs before: Hash[String, String]
    # @rbs after: Hash[String, String]
    # @rbs return: Array[String]
    def self.changed(before, after)
      (before.keys | after.keys).sort.reject { before[_1] == after[_1] }
    end

    # A unified diff between two sets of files, with paths as the project
    # names them.
    #
    # @rbs before: Hash[String, String]
    # @rbs after: Hash[String, String]
    # @rbs return: String
    def self.diff(before, after)
      return "" if changed(before, after).empty?

      Dir.mktmpdir("sigmold-review") do |dir|
        { "a" => before, "b" => after }.each do |side, contents|
          FileUtils.mkdir_p(File.join(dir, side))
          contents.each do |path, text|
            FileUtils.mkdir_p(File.join(dir, side, File.dirname(path)))
            File.write(File.join(dir, side, path), text)
          end
        end
        out = IO.popen(%w[git diff --no-index --no-color a b], chdir: dir, &:read).to_s
        out.gsub(%r{(?<=\s)([ab])/[ab]/}, '\1/').gsub(%r{(?<=^--- |^\+\+\+ )([ab])/[ab]/}, '\1/')
      end
    end

    # @rbs args: String
    # @rbs return: String
    def self.git(*args)
      out = IO.popen(["git", *args], err: File::NULL, &:read).to_s
      raise ArgumentError, "sigmold review: git #{args.first} failed for #{args.inspect}" unless $?&.success?

      out
    end
  end
end
