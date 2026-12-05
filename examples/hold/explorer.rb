# frozen_string_literal: true

# Explorer for QuintDriver::Hold: random calls from outside, and calls the
# held block makes on the same Hold from inside.
module Explorer
  NAMES = ["a", "b", :c].freeze

  module_function

  def plan(r)
    Array.new(r.rand(1..8)) do
      name = NAMES.sample(random: r)
      case r.rand(9)
      when 0, 1, 2 then [:start, name, script(r)]
      when 3 then [:finish, name]
      when 4 then [:resume, name]
      when 5 then [:drop, name]
      when 6 then [:held?, name]
      when 7 then [:held]
      else [:pause, r.rand(5)]
      end
    end
  end

  def script(r)
    Array.new(r.rand(0..3)) do
      case r.rand(11)
      when 0 then [:raise, "boom#{r.rand(3)}"]
      when 1 then [:enum_pause]
      when 2 then [:fiber_yield]
      when 3 then [:other_hold_pause]
      when 4 then [:nested_start]
      when 5 then [:inside, %i[held held? finish resume drop].sample(random: r), NAMES.sample(random: r)]
      else [:pause, r.rand(5)]
      end
    end + [[:value, r.rand(5)]]
  end

  # One entry per operation, then the block log and what is held at the end.
  def run(klass, ops)
    hold = klass.new
    log = []
    results = ops.map { |op| [op[0], *attempt { call(klass, hold, log, op) }] }
    results + [[:log, log], [:held_at_end, clean(hold.held)]]
  end

  # Each log entry is a step of its own, so the first difference is precise.
  def steps(observation)
    observation.flat_map { |entry| entry[0] == :log ? entry[1].map { [:log, *_1] } : [entry] }
  end

  # A coarse name, so one key groups every sequence that parts the same way.
  def label(step)
    return "end of run" if step.nil?

    case step
    in [:log, :inside, m, [outcome, *]] then "inside the held call, #{m} -> #{outcome}"
    in [:log, kind, *] then "block log: #{kind}"
    in [:held_at_end, *] then "held at the end"
    in [op, outcome, *] then "#{op} -> #{outcome}"
    end
  end

  def call(klass, hold, log, op)
    case op[0]
    when :start
      _, name, script = op
      hold.start(name) do
        begin
          last = nil
          script.each do |step, *args|
            case step
            when :pause then log << [:resumed_from, hold.pause(args[0])]
            when :raise then raise args[0]
            when :enum_pause then Enumerator.new { |y| hold.pause(:e); y << 1 }.next
            when :fiber_yield then Fiber.yield(:raw)
            when :other_hold_pause then klass.new.pause(:other)
            when :nested_start then log << [:nested, hold.start(:inner) { hold.pause(:ip); :iv }]
            when :inside
              m, n = args
              log << [:inside, m, attempt { m == :held ? hold.held : hold.public_send(m, n).then { m == :drop ? :void : _1 } }]
            when :value then last = args[0]
            end
          end
          last
        ensure
          log << [:ensure, name]
        end
      end
    when :drop then hold.drop(op[1]).then { :void } # void in the signature
    when :finish, :resume, :held? then hold.public_send(op[0], op[1])
    when :held then hold.held
    when :pause then hold.pause(op[1])
    end
  end

  def attempt
    [:ok, clean(yield)]
  rescue Exception => e # rubocop:disable Lint/RescueException
    [:err, e.class.name.split("::").last, e.message]
  end

  def clean(v)
    case v
    when Integer, String, Symbol, nil, true, false then v
    when Array then v.map { clean(_1) }
    else :void
    end
  end
end
