# AGENTS.md

Context for agents that work in this repository.

## What this is

sigmold supports a loop where people shape a Ruby class first, in RBS signatures and tests, and a coding agent pours the code into `lib/` later.
It checks the mold: holes left in the code (`holes`), whether `sig/` shows the real public surface (`surface`), and where the signatures and tests do not yet decide what the code does (`hide` and `gaps`).

## Layout

- `lib/sigmold.rb` loads the pieces and holds `Impl`, `Comparison`, and the report of `gaps`.
- `lib/sigmold/hole.rb` is what user code calls: `Sigmold.hole` and `Sigmold.absurd`. It has no dependency.
- `lib/sigmold/holes.rb` is the one file that touches Steep's type check service, which is not a public API.
- `lib/sigmold/surface_check.rb` compares a loaded namespace with its signatures through the `rbs` gem.
- `lib/sigmold/surface.rb` cuts an RBS file to its public surface for `hide`.
- `exe/sigmold` is the command. `examples/hold/explorer.rb` drives `gaps` for a Fiber-based class, and `examples/shop/` holds two holes for `holes`.

## Visibility

This repository is private today and may turn public.
Write all committed text in English. `README.ja.md` is the one Japanese file and follows `README.md` in the same commit, one sentence per line, with no em dash.
Do not reference private tools, private repositories, or internal working documents in committed content.

## Rules

- No runtime dependency. `holes` needs `steep` and `surface` needs `rbs` in the user's bundle; they are required when the command runs.
- Development dependencies are pinned exactly. Add one only with the owner's approval.
- `lib/` carries rbs-inline type comments. A change to `lib/` keeps `bundle exec steep check` clean and regenerates `sig/generated/` in the same commit.
- Comments say why. Each file starts with its responsibility.
- `main` is pushed directly.
- A release or a change of the repository's visibility is the owner's to run.

## Commands

- `bin/test` runs every test. `bin/test test/tools_test.rb` runs one file.
- `bundle exec rbs-inline --output=sig/generated lib` writes `sig/generated/`.
- `bundle exec steep check` checks `lib/` against `sig/`.
