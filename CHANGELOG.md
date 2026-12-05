# Changelog

## [Unreleased]

- `sigmold check` runs holes, strict, surface, and calls as `sigmold.yml` says.
- `sigmold strict` lists Steep diagnostics at any level, `untyped` in type comments, `steep:ignore`, and `untyped` in public signatures.
- `sigmold calls` lists the methods the tests call past `sig/`, and the declared methods no test calls.
- `sigmold pour` has an agent write a file again from the mold, and compares the rewrites that pass the tests.
- `sigmold gaps` draws its calls from the signature, so it needs no explorer written by hand. An error counts by its class unless `--messages` is given.
- `sigmold holes`, `surface`, `hide`, and `gaps`.
