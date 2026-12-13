# sigmold

Shape a Ruby class first, in RBS signatures and tests, and pour the code in later.
Coding agents write all of it: `sig/`, the tests, and `lib/`. People review only `sig/` and the tests, and sigmold checks that `lib/` stays in that mold.

## The loop

1. The agent writes the signature in `sig/` and the tests, and leaves each body as `Sigmold.hole("name")`. A person reviews them with `sigmold review`.
2. `sigmold holes` tells the agent the type each hole must become and the variables in scope.
3. When the holes are filled, `sigmold check` must pass. It holds the code to the mold:
   - **holes**: no hole is left.
   - **strict**: nothing lets the code past its types.
   - **surface**: `sig/` shows every public method of `lib/`, and only those.
   - **calls**: the tests pass, call only what `sig/` declares, and call all of it.
4. `sigmold pour` asks whether the mold decides the code. It hides the file, has an agent write it again from `sig/` and the tests alone, and runs the same random calls on the original and on each rewrite. Each place where they part is a question for the owner, with the calls in Ruby and what each version did: make it a contract (the report offers the test for each answer; the agent adds it, and the owner reviews it), or mark it free.

## Commands

- `sigmold check [DIR]` runs holes, strict, surface, and calls, as `sigmold.yml` says:

  ```yaml
  namespace: Shop                     # the module sig/ shapes
  test: ruby -Ilib test/cart_test.rb  # what runs its tests
  # require: shop                     # what loads it from lib/, when the name differs
  # sig: [sig]                        # the signature folders
  ```

- `sigmold holes [DIR]` lists each hole with the type Steep wants there and the local variables in scope.
- `sigmold strict [DIR]` lists every Steep diagnostic at any level, `untyped` in type comments, `steep:ignore`, and `untyped` in public signatures. A Steepfile's defaults show `case/in` (UnsupportedSyntax) only as a hint, and Steep does not check its body. When `untyped` in a signature is meant, mark it `%a{sigmold:untyped}`.
- `sigmold surface NAMESPACE` reports public methods in `lib/` missing from `sig/` and methods declared public in `sig/` that are private or protected in `lib/`.
  For example, rbs-inline does not read `private_class_method :name`.
  In the unreleased version, an override can use a public signature inherited from the project.
  A new public method or a private method made public still needs a public declaration.
- `sigmold calls NAMESPACE -- TEST COMMAND` runs the tests and lists the methods of NAMESPACE they call that `sig/` does not declare public, and the declared methods no test calls. Mark one that needs no test `%a{sigmold:untested}`.
  When a test calls an override with an inherited public signature, the call counts toward that declaration.
  Test helpers can share the namespace. The recorder skips the helpers themselves and records the library methods they call.
  If the tests fail, `calls` exits 1 even when they covered every declared method.
  Sigmold loads the RBS libraries listed under `dependencies` in each signature directory's `manifest.yaml`.
  For `surface` and `calls`, add any other libraries with `--library NAME`, as in `sigmold surface Shop --library date --library pathname`.
- `sigmold pour FILE --sig SIG --agent CMD --into DIR --test CMD --const CLASS [--times N]` writes FILE again N times (2 by default), each in a copy of the checkout without FILE and with SIG cut to its public surface. CMD gets the brief on its standard input and in `SIGMOLD_BRIEF`. The agent may declare its private parts in SIG after a `private` line, so its code can pass `strict`; a rewrite that changes the public part does not count. The rewrites that pass the tests are compared as `gaps` does: with the original, or with each other when FILE is still all holes.
- `sigmold gaps --const CLASS original=PATH rewrite=PATH...` runs the same random calls on each version and groups where they part. The calls come from the signature: `new`, then public instance and singleton methods with values drawn from their parameter types (a module gets only its own methods). A returned object of the namespace counts by what its readers return. An error counts by its class; add `--messages` to compare its message too. A step you leave free is written in the signature, so the reviewer sees it next to the contract: `%a{sigmold:free: new -> raises ArgumentError}` above the class, or `%a{sigmold:free: returns}` on a method. `--free FILE` still takes keys or steps, one per line. `--explorer E.rb` replaces the drawn calls with your own.
- `sigmold review [BASE [HEAD]] [--sig DIR]... [--tests DIR]...` shows what a person reviews from BASE (`HEAD` by default) to HEAD (the working tree by default): the diff of the public part of `sig/` and of the tests (`test/` and `spec/` by default). It also lists the dependencies the public signatures name that came or went, such as `+ Shop::Cart -> Shop::Coupon`. It only names a changed file of `lib/`, and a signature whose private part alone changed.
- `sigmold deps [--sig DIR]...` lists the classes each class's public signature names, the way a reader of C++ headers reads the includes, and exits 1 on a cycle among them.
- `sigmold hide FILE --sig SIG --into DIR` makes the copy `pour` gives the agent, and prints the brief.

Each command exits 1 when it finds something, so CI can require none.

## An example

`examples/shop` is a mold that `sigmold check` passes. Two agents poured `lib/shop.rb` from it:

```
$ sigmold pour lib/shop.rb --sig sig/shop.rbs --agent "claude -p --permission-mode acceptEdits" \
    --into /tmp/pour --test "ruby -Ilib test/cart_test.rb" --const Shop::Cart
rewrite1: written, tests pass (/tmp/pour/rewrite1/lib/shop.rb)
rewrite2: written, tests pass (/tmp/pour/rewrite2/lib/shop.rb)

2000 runs, 56 differ, 1 questions

1. What should the last line do? 56 runs part here.
     cart = Shop::Cart.new
     cart.add(Shop::Item.new(name: "b", price: 7), 8)
     cart.add(Shop::Item.new(name: "b", price: -1), 12)
     cart.total
   original: => -20
   rewrite1, rewrite2: => 44
   the rewrites agree and the original differs: check the original
   To make one the contract, a test:
     like original:
       cart = Shop::Cart.new
       cart.add(Shop::Item.new(name: "b", price: 7), 8)
       cart.add(Shop::Item.new(name: "b", price: -1), 12)
       assert_equal(-20, cart.total)
     like rewrite1, rewrite2:
       cart = Shop::Cart.new
       cart.add(Shop::Item.new(name: "b", price: 7), 8)
       cart.add(Shop::Item.new(name: "b", price: -1), 12)
       assert_equal(44, cart.total)
   To leave it free, write this above the class in sig/:
     %a{sigmold:free: total -> returns}
```

The signature said "adding an item already in the cart adds to its quantity", but not what "the same item" is.
The original keyed lines by name and kept the newest price; both agents keyed them by the whole item.
The owner chose the agents' reading. An agent wrote it into the signature and added the test the report offered, and the owner reviewed them with `sigmold review`.
Three more rewrites then matched the original on all 3000 runs: the mold decides this class.

## In the code

```ruby
# @rbs (Array[Item], Integer?) -> Integer
def total(items, coupon)
  Sigmold.hole("total")      # Steep: Cannot allow method body have type ::Sigmold::Hole because declared as type ::Integer
end

# @rbs (Circle | Rect | Tri) -> Integer
def area(shape)
  case shape
  when Circle then shape.r * shape.r * 3
  when Rect then shape.w * shape.h
  else Sigmold.absurd(shape) # Steep: Cannot pass a value of type ::Tri as an argument of type bot
  end
end
```

`raise NotImplementedError` passes Steep in silence; a hole names its type.
Steep 2.1 does not type check `case/in`, so write exhaustive branches with `case/when` and `Sigmold.absurd`.

## Install

```ruby
# Gemfile
gem "sigmold", require: false
gem "steep", require: false
```

```ruby
# Steepfile
target :lib do
  signature "sig"
  check "lib"
  library "sigmold" # the type of Sigmold.hole; the gem ships its signatures
end
```

Code that calls `Sigmold.hole` needs `require "sigmold/hole"`, which loads nothing else.

## Requirements

Ruby 3.4 or later. `holes`, `strict`, and `check` read Steep's type check service, so the project needs `steep` in its bundle. `surface`, `calls`, and `gaps` need `rbs`, which comes with Steep. sigmold itself has no runtime dependency.

## License

MIT

---

[Japanese](README.ja.md)
