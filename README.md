# sigmold

Shape a Ruby class first, in RBS signatures and tests, and pour the code in later.
sigmold checks the mold: where the code is still to be written, whether the signatures show the real entry points, and where the shape does not yet decide what the code does.

It is built for a loop where people write and review `sig/` and the tests, and a coding agent writes `lib/`.

## Commands

- `sigmold holes [DIR]` lists each `Sigmold.hole("name")` left in the code, with the type Steep wants there and the local variables in scope. It exits 1 while a hole is left, so CI can require none.
- `sigmold surface NAMESPACE` lists public methods that `lib/` has and `sig/` does not declare, and methods that `sig/` declares public while `lib/` keeps them private. rbs-inline does not read `private_class_method :name`, so this happens.
- `sigmold hide FILE --sig SIG --into DIR` copies the checkout without FILE, cuts SIG to its public surface, and prints the brief for an agent that writes FILE again from the signature and the tests only.
- `sigmold gaps --explorer E.rb --root MOD --const CLASS original=PATH rewrite=PATH...` runs the same random operations on the original and on each rewrite. Each place where they part is behavior the signature and tests do not state. Differences are shrunk and grouped, so one group is one question: make it a contract (add a test) or mark it free (add its key to `--free FILE`). When the rewrites agree and only the original differs, check the original.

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

## Requirements

Ruby 3.3 or later. `sigmold holes` reads Steep's type check service, so the project needs `steep` in its bundle; sigmold itself has no runtime dependency.

[Japanese](README.ja.md)
