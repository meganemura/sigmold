# frozen_string_literal: true
# rbs_inline: enabled

require_relative "signature"

module Sigmold
  # An explorer built from a class's signature, so `gaps` needs no explorer
  # written by hand. It makes one instance with `new`, then calls the
  # public instance methods with values drawn from their parameter types,
  # and observes each return value, each raised error, and each block call.
  #
  # Values stay plain data in the plan (a class in the namespace is a
  # `[:build, name, args, keywords]` node), so a plan prints, shrinks, and
  # replays on every implementation the same way. A method whose parameter
  # type it cannot draw is left out and named in +skipped+.
  class Explore
    STRINGS = ["a", "b", "tea", ""].freeze
    SYMBOLS = %i[a b].freeze
    DEPTH = 2

    attr_reader :skipped #: Array[String]

    # +const+ is the class to explore under its full name, such as
    # "Shop::Cart"; +root+ is the module the implementation file opens.
    #
    # @rbs signature: Signature
    # @rbs const: String
    # @rbs root: String
    # @rbs length: Range[Integer]
    # @rbs messages: bool
    def initialize(signature, const, root:, length: 1..8, messages: false) #: void
      @messages = messages
      @signature = signature
      @const = const
      @root = root
      @length = length
      entries = signature.entries(const)
      @new = entries.find { _1.singleton && _1.name == :new }
      @methods, skipped = entries.reject(&:singleton).partition { |e| e.types.any? { drawable?(_1) } }
      @skipped = skipped.map(&:id)
    end

    # @rbs random: Random
    # @rbs return: Array[untyped]
    def plan(random)
      made = @new && @new.types.select { drawable?(_1) }.sample(random:)
      nothing = [[], {}, nil] #: [Array[untyped], Hash[String, untyped], untyped]
      first = [:new, *(made ? arguments(made, random) : nothing)]
      calls = Array.new(random.rand(@length)) do
        entry = @methods.sample(random:) or break []
        type = entry.types.select { drawable?(_1) }.sample(random:)
        [entry.name, *arguments(type, random)]
      end
      [first, *calls]
    end

    # One entry per operation: what it returned or raised, and what the
    # block it was given saw.
    #
    # @rbs klass: untyped
    # @rbs ops: Array[untyped]
    # @rbs return: Array[untyped]
    def run(klass, ops)
      space = klass.name.delete_suffix(@const.delete_prefix(@root))
      resolve = ->(name) { Object.const_get(name.sub(/\A#{Regexp.escape(@root)}(?=::|\z)/, space)) }
      subject = nil #: untyped
      value_of = ->(node) { build(node, resolve, subject) }
      ops.map do |name, args, keywords, block|
        yielded = [] #: Array[untyped]
        outcome = attempt(subject) do
          values = value_of.(args)
          options = value_of.(keywords).transform_keys(&:to_sym) #: Hash[Symbol, untyped]
          proc = block && ->(*given) { yielded << observe(given, subject); value_of.(block[1]) }
          if name == :new
            subject = klass.new(*values, **options, &proc)
            :made
          else
            subject.public_send(name, *values, **options, &proc)
          end
        end
        yielded.empty? ? [name, *outcome] : [name, *outcome, [:yielded, yielded]]
      end
    end

    # Each operation is a step, so a key names the first call that parts.
    #
    # @rbs observation: Array[untyped]
    # @rbs return: Array[untyped]
    def steps(observation) = observation

    # @rbs step: untyped
    # @rbs return: String
    def label(step)
      return "end of run" if step.nil?

      "#{step[0]} -> #{step[1] == :ok ? 'returns' : "raises #{step[2]}"}"
    end

    private

    # @rbs type: untyped
    def drawable?(type) #: bool
      function = type.type
      return false unless function.respond_to?(:required_positionals)

      params = params_of(type)
      block = type.block
      block_ok = block.nil? || draw?(block.type.return_type, 0)
      params.all? { draw?(_1.type, 0) } && block_ok
    end

    # @rbs type: untyped
    # @rbs depth: Integer
    def draw?(type, depth) #: bool
      case kind(type)
      when :base, :literal, :instance then true
      when :union then type.types.all? { draw?(_1, depth) }
      when :optional then draw?(type.type, depth)
      when :tuple then type.types.all? { draw?(_1, depth) }
      when :record then type.fields.values.all? { draw?(_1, depth) }
      when :generic then type.args.all? { draw?(_1, depth) }
      when :build
        return false if depth >= DEPTH

        made = @signature.entries(name_of(type)).find { _1.singleton && _1.name == :new }
        !made.nil? && made.types.any? { |t| params_of(t).all? { draw?(_1.type, depth + 1) } }
      else false
      end
    end

    # @rbs type: untyped
    # @rbs random: Random
    # @rbs return: [Array[untyped], Hash[String, untyped], untyped]
    def arguments(type, random)
      function = type.type
      args = function.required_positionals.map { draw(_1.type, random, 0) }
      # Ruby fills trailing positionals first, so optional ones go in only
      # when there are none after them.
      if function.trailing_positionals.empty?
        function.optional_positionals.each { |p| random.rand(2).zero? ? (break) : args << draw(p.type, random, 0) }
      end
      args += function.trailing_positionals.map { draw(_1.type, random, 0) }
      keywords = function.required_keywords.to_h { [_1.to_s, draw(_2.type, random, 0)] }
      function.optional_keywords.each { |k, p| keywords[k.to_s] = draw(p.type, random, 0) if random.rand(2).zero? }
      # A block is a node of its own, so one whose drawn value is nil or
      # false is still given.
      block = type.block && (type.block.required || random.rand(2).zero?) ? [:block, draw(type.block.type.return_type, random, 0)] : nil
      [args, keywords, block]
    end

    # @rbs type: untyped
    # @rbs random: Random
    # @rbs depth: Integer
    # @rbs return: untyped
    def draw(type, random, depth)
      case kind(type)
      when :literal then type.literal
      when :union then draw(type.types.sample(random:), random, depth)
      when :optional then random.rand(4).zero? ? nil : draw(type.type, random, depth)
      when :tuple then type.types.map { draw(_1, random, depth) }
      when :record then type.fields.to_h { [_1, draw(_2, random, depth)] }
      when :generic then generic(type, random, depth)
      when :build then build_node(type, random, depth)
      when :instance then [:subject]
      else base(type, random)
      end
    end

    # @rbs type: untyped
    # @rbs random: Random
    # @rbs return: untyped
    def base(type, random)
      case type.to_s
      when "::Integer" then random.rand(-2..12)
      when "::Float" then random.rand(-2..12) / 2.0
      when "::String" then STRINGS.sample(random:)
      when "::Symbol" then SYMBOLS.sample(random:)
      when "bool", "boolish" then random.rand(2).zero?
      when "nil", "void" then nil
      else [nil, 0, "a", :a, true].sample(random:)
      end
    end

    # @rbs type: untyped
    # @rbs random: Random
    # @rbs depth: Integer
    # @rbs return: untyped
    def generic(type, random, depth)
      size = random.rand(0..3)
      case type.name.to_s
      when "::Array" then Array.new(size) { draw(type.args[0], random, depth) }
      when "::Hash" then Array.new(size) { [draw(type.args[0], random, depth), draw(type.args[1], random, depth)] }.to_h
      end
    end

    # @rbs type: untyped
    # @rbs random: Random
    # @rbs depth: Integer
    # @rbs return: untyped
    def build_node(type, random, depth)
      made = @signature.entries(name_of(type)).find { _1.singleton && _1.name == :new } or raise "no new"
      usable = made.types.select { |t| params_of(t).all? { draw?(_1.type, depth + 1) } }
      args, keywords, = arguments(usable.sample(random:), random)
      [:build, name_of(type), args, keywords]
    end

    BASE = %w[::Integer ::Float ::String ::Symbol bool boolish nil void untyped].freeze

    # @rbs type: untyped
    # @rbs return: Symbol
    def kind(type)
      class_name = type.class.name.to_s.split("::").last
      case class_name
      when "Literal" then :literal
      when "Union" then :union
      when "Optional" then :optional
      when "Tuple" then :tuple
      when "Record" then :record
      when "Bool", "Nil", "Void", "Top" then :base
      when "Instance", "Self" then :instance
      when "ClassInstance"
        name = type.name.to_s
        if %w[::Array ::Hash].include?(name) then :generic
        elsif BASE.include?(name) then :base
        elsif in_root?(name.delete_prefix("::")) then :build
        else :other
        end
      else BASE.include?(type.to_s) ? :base : :other
      end
    end

    # @rbs type: untyped
    # @rbs return: String
    def name_of(type)
      type.name.to_s.delete_prefix("::")
    end

    # @rbs type: untyped
    # @rbs return: Array[untyped]
    def params_of(type)
      f = type.type
      params = f.required_positionals + f.optional_positionals + f.trailing_positionals + f.required_keywords.values +
               f.optional_keywords.values
      f.rest_positionals ? params + [f.rest_positionals] : params
    end

    # @rbs name: String
    def in_root?(name) #: bool
      name == @root || name.start_with?("#{@root}::")
    end

    # Turns plan data into values for one implementation. `[:subject]`
    # stands for the instance under test, where a parameter wants one.
    #
    # @rbs node: untyped
    # @rbs resolve: ^(String) -> untyped
    # @rbs subject: untyped
    # @rbs return: untyped
    def build(node, resolve, subject)
      again = ->(inner) { build(inner, resolve, subject) }
      if node == [:subject]
        subject
      elsif node.is_a?(Array) && node[0] == :build
        _, name, args, keywords = node
        options = again.(keywords).transform_keys(&:to_sym) #: Hash[Symbol, untyped]
        resolve.(name).new(*again.(args), **options)
      elsif node.is_a?(Array)
        node.map(&again)
      elsif node.is_a?(Hash)
        node.to_h { [again.(_1), again.(_2)] }
      else
        node
      end
    end

    # @rbs subject: untyped
    # @rbs &block: () -> untyped
    # @rbs return: Array[untyped]
    def attempt(subject, &block)
      [:ok, observe(block.call, subject)]
    rescue Exception => e # rubocop:disable Lint/RescueException
      # Tests pin the class of an error far more often than its words, so
      # the words count only when asked for.
      @messages ? [:err, e.class.name, e.message.gsub(/0x\h+/, "0x?")] : [:err, e.class.name]
    end

    # A plain value both implementations can be compared by. An object of
    # the namespace shows its class and its public readers when it is Data.
    #
    # @rbs value: untyped
    # @rbs subject: untyped
    # @rbs return: untyped
    def observe(value, subject)
      case value
      when Integer, Float, String, Symbol, nil, true, false then value
      when Array then value.map { observe(_1, subject) }
      when Hash then value.to_h { [observe(_1, subject), observe(_2, subject)] }
      else
        return :self if subject && value.equal?(subject)
        return [value.class.name, observe(value.to_h, subject)] if value.is_a?(Data)

        [:object, value.class.name]
      end
    end
  end
end
