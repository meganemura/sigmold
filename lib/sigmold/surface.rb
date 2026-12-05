# frozen_string_literal: true
# rbs_inline: enabled

module Sigmold
  # Cuts an RBS file down to what callers see, so the rewriting agent does
  # not inherit the original's private shape, and writes its brief.
  module Surface
    # Drops instance variable declarations and everything after a bare
    # `private` line in each class body. A `private def` line goes too.
    #
    # @rbs rbs: String
    # @rbs return: String
    def self.public_only(rbs)
      out = [] #: Array[String]
      hidden = nil #: Integer?
      rbs.each_line do |line|
        indent = line[/\A */].to_s.size
        if hidden
          next unless line.strip == "end" && indent < hidden

          hidden = nil
        end
        if line.strip == "private"
          hidden = indent
          next
        end
        next if line =~ /\A\s*@\w+: / || line =~ /\A\s*private def /

        out << line
      end
      out.join.gsub(/\n{3,}/, "\n\n").gsub(/\n\n(\s*end\n)/, "\n\\1").gsub(/^(\s*(?:class|module) [^\n]*\n)\n+/, "\\1")
    end

    # @rbs file: String
    # @rbs sig: String
    # @rbs into: String
    # @rbs return: String
    def self.brief(file, sig, into)
      <<~BRIEF
        Work only inside #{into}. #{file} was removed. Write it again.
        Read only the public signature #{sig}, the tests, and the other files of lib/.
        Do not read README, CHANGELOG, docs, skills, or anything outside #{into}.
        Do not edit the tests. Do not change what #{sig} declares. Your code's private
        parts, its instance variables, constants, and private methods, may be
        declared in #{sig} after a `private` line at the end of the class or module;
        a private singleton method is written `private def self.name: ...`, because
        RBS keeps `private` for instance methods. Write no `untyped` and no
        `steep:ignore`. Run the tests that cover #{file}, and `steep check` when there
        is a Steepfile.
        Report which behavior the signature and tests left open, and what you chose.
      BRIEF
    end
  end
end
