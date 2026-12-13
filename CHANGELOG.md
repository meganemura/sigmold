# Changelog

## [Unreleased]

- The gem needs Ruby 3.4 or later. Ruby 3.3 is no longer supported.
- Sigmold reads dependencies from each local signature directory's `manifest.yaml`. The `surface` and `calls` commands still accept extra libraries through `--library`.

- A return value such as `[:yielded, 42]` is preserved in comparisons and generated assertions even when the method also yields to a block.
- Steep and Scarp check Sigmold at hint level in CI. The generated signatures now include the explorer and comparison state.

- `calls` avoids copying the whole stack on each recursive call when the immediate caller is in the tests or the library.
- The RBS for the signature reader declares its list of input directories as `Array[String]`.
- `calls` skips helpers defined by the tests under the application's namespace and still records their calls into the library.
- `calls` recognizes the same inherited public methods as `surface` and counts calls to overrides toward their declaring signatures.
- Sigmold can look up nested type names with RBS 3.4, which ships with Ruby 3.3. The signatures declare their dependency on `pathname` for versions where it is outside core.
- `calls` credits an alias under the name used by the test, for both instance and class methods.
- `surface` recognizes an override covered by an inherited public signature in the project. It still reports a new method or a private method made public.

- `surface` finds nested classes and modules even when the namespace defines its own `.constants` or `.const_get`.

- `calls` exits 1 when the test command fails even if it covered every declared method. Both `calls` and `check` report the signal number when a signal ends the command.

- `surface` and `calls` accept repeated `--library NAME` options to load RBS libraries alongside project signatures.

- `surface` and `calls` no longer invoke a class or module’s own `.name` method when looking up its RBS declaration.

- The signature of `Sigmold.absurd` carries `%a{rbs:test:skip}`. Every call that reaches it breaks its `bot` parameter by design, so RBS's runtime type check no longer reports one.
- The `out` parameter of `Sigmold::Check.run`, `Check.section`, `Calls.record`, `CallsRecorder.start`, and `Pour.run` has its type in `sig/` instead of `untyped`. `Check.run` and `Check.section` take `IO | StringIO`, so the signatures now need RBS's `stringio` library.

## [0.1.0]

The first release.

- `sigmold holes` lists each `Sigmold.hole` left in the code, with the type it must become and the variables in scope. `Sigmold.absurd` makes Steep name a case a `case/when` leaves out.
- `sigmold strict` lists what lets code past its types: Steep diagnostics at any level, `untyped` in type comments, `steep:ignore`, and `untyped` in public signatures.
- `sigmold surface` lists the public methods `lib/` has and `sig/` does not declare, and the methods `sig/` declares public that `lib/` keeps private.
- `sigmold calls` runs the tests and lists the methods they call past `sig/`, and the declared methods no test calls.
- `sigmold check` runs holes, strict, surface, and calls as `sigmold.yml` says.
- `sigmold pour` has an agent write a file again from the public signature and the tests, and compares the rewrites that pass the tests with the original, or with each other when the file is still all holes. The agent may declare its private parts after a `private` line.
- `sigmold gaps` runs the same random calls, drawn from the signature, on each version and asks a question where they part: the calls as Ruby, what each version did, a test that makes each answer the contract, and the annotation that leaves it free.
- A signature leaves a step free with `%a{sigmold:free: <step>}` above a class or module, or `%a{sigmold:free: <outcome>}` on a method.
- `sigmold review` shows what a person reviews between two commits: the public part of `sig/`, the tests, and the dependencies the public signatures name.
- `sigmold deps` lists the classes each public signature names, and exits 1 on a cycle.
- `sigmold hide` makes the copy `pour` gives the agent, and prints its brief.
