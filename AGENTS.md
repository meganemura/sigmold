# AGENTS.md

Context for agents that work in this repository.

## What this is

sigmold supports a loop where a coding agent shapes a Ruby class first, in RBS signatures and tests, and pours the code into `lib/` later. People review only the signatures and the tests (`review`).
It checks the mold: holes left in the code (`holes`), ways code gets past its types (`strict`), whether `sig/` shows the real public surface (`surface`), whether the tests stay on that surface and cover it (`calls`), and where the signatures and tests do not yet decide what the code does (`pour` and `gaps`). `check` runs the first four.

## Layout

- `lib/sigmold.rb` loads the pieces and holds `Impl`, `Comparison`, and the report of `gaps`.
- `lib/sigmold/hole.rb` is what user code calls: `Sigmold.hole` and `Sigmold.absurd`. It has no dependency.
- `lib/sigmold/typecheck.rb` is the one file that touches Steep's type check service, which is not a public API. `holes.rb` and `strict.rb` read its typings.
- `lib/sigmold/signature.rb` reads the public surface of a namespace from RBS. `surface_check.rb`, `calls.rb`, `strict.rb`, and `explore.rb` start from it.
- `lib/sigmold/calls_recorder.rb` is loaded with `-r` into the test process that `calls` starts. It loads nothing else.
- `lib/sigmold/explore.rb` draws the calls of `gaps` from a signature. `pour.rb` makes the hidden copies and runs the agent. `review.rb` shows the public sig and test diff. `deps.rb` reads which classes a public signature names. `surface.rb` cuts an RBS file to its public surface. `check.rb` reads `sigmold.yml`.
- `exe/sigmold` is the command. `examples/shop/` is a poured mold that CI checks with `sigmold check`. `examples/hold/explorer.rb` is an explorer written by hand for a Fiber-based class.
- `test/fixtures/` holds one small project per check.

## Visibility

This repository is private today and may turn public.
Write all committed text in English. `README.ja.md` is the one Japanese file and follows `README.md` in the same commit, one sentence per line, with no em dash.
Do not reference private tools, private repositories, or internal working documents in committed content.

## Rules

- No runtime dependency. `holes`, `strict`, and `check` need `steep`, and `surface`, `calls`, and `gaps` need `rbs`, in the user's bundle; they are required when the command runs.
- Development dependencies are pinned exactly. Add one only with the owner's approval.
- `lib/` carries rbs-inline type comments. A change to `lib/` keeps `bundle exec steep check` clean and regenerates `sig/generated/` in the same commit.
- `examples/shop` passes `sigmold check`, and `sigmold surface Sigmold` passes on sigmold itself. CI runs both.
- Every change a user can notice adds a line under `## [Unreleased]` in `CHANGELOG.md`.
- Comments say why. Each file starts with its responsibility.
- `main` is pushed directly.
- A release or a change of the repository's visibility is the owner's to run.

## Commands

- `bin/test` runs every test. `bin/test test/mold_test.rb` runs one file.
- `bundle exec rbs-inline --output=sig/generated lib` writes `sig/generated/`.
- `bundle exec steep check` checks `lib/` against `sig/`.
- `cd examples/shop && bundle exec ../../exe/sigmold check` checks the example mold.
