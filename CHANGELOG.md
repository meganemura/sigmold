# Changelog

## [Unreleased]

- The README says how a project gets the type of `Sigmold.hole`: `library "sigmold"` in the Steepfile.
- `sigmold deps` lists the classes each public signature names and exits 1 on a cycle; `sigmold review` shows the dependencies that came or went.
- A signature marks a step free with `%a{sigmold:free: <step>}` above a class or module, or `%a{sigmold:free: <outcome>}` on a method; `gaps` and `pour` leave it out, with any argument it could not build. A free step matches whichever versions part there.
- `sigmold gaps` asks each question in plain words: the calls, what each group of versions did, a test that makes each answer the contract, and the line that leaves it free.
- `sigmold review [BASE [HEAD]]` shows the diff of the public part of `sig/` and of the tests, and only names the code and the private parts that changed.
- `sigmold pour` lets the agent declare its private parts in the signature after a `private` line, and does not count a rewrite that changes the public part.
- `sigmold gaps` reports an argument that one version could not build under the question about the `new` that refused it, not as a question of its own.
- `sigmold strict` no longer says a method is missing when `attr_reader`, `attr_writer`, or `attr_accessor` in Ruby defines it.
- `sigmold calls` counts a call a test makes through a library, such as minitest's `assert_operator` reaching `<=>`.
- `sigmold gaps` explores a module's singleton methods and a class's own, reads the zero-argument methods of a namespace object it returns, and draws strings from pieces such as spaces and newlines. A question names the argument it could not build, and shrinking keeps the call that makes the object.
- `sigmold gaps --const` takes the full class name, such as `Shop::Cart`. `sigmold pour` on a file made of holes compares the rewrites with each other.
- `sigmold check` runs holes, strict, surface, and calls as `sigmold.yml` says.
- `sigmold strict` lists Steep diagnostics at any level, `untyped` in type comments, `steep:ignore`, and `untyped` in public signatures.
- `sigmold calls` lists the methods the tests call past `sig/`, and the declared methods no test calls.
- `sigmold pour` has an agent write a file again from the mold, and compares the rewrites that pass the tests.
- `sigmold gaps` draws its calls from the signature, so it needs no explorer written by hand. An error counts by its class unless `--messages` is given.
- `sigmold gaps` prints each question as Ruby calls and the outcome that parts. It draws a type variable from a few names, lets a block call back into the object, and ignores what a `void` method returns.
- `sigmold holes`, `surface`, `hide`, and `gaps`.
