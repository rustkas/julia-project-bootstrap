# JuliaProjectBootstrap.jl

**Modern Julia project generator** for Julia 1.13+.

**Latest release: v0.5.0** — see [Release notes](#release-notes) for details.

`JuliaProjectBootstrap.jl` creates Julia packages that follow the modern
project model: a package at the root, a `Workspace` with separate test,
documentation, and benchmarks environments, and a working CLI. It does
not reimplement Pkg — it orchestrates the official `Pkg` API to produce
a valid, reproducible project layout.

## Requirements

- Julia 1.13 or newer — required by both the generator and the projects
  it produces
- Git (optional — used by `release.jl` for working-tree / tag checks and
  by `create_project` for AutoGit; generated projects still work without
  a `.git/` when `--no-git` is passed or when `git` is not installed)

The generator itself has **no third-party dependencies** — only Julia
standard libraries (`Pkg`, `TOML`, `UUIDs`). Generated projects declare
their own dependencies per environment: `Test` for `test/`,
`Documenter.jl` for `docs/`, and `BenchmarkTools.jl` for `benchmarks/`.
No manual installation of these packages is required: `Pkg` resolves
and installs the dependencies of each environment on demand.

## Installation

### As a Julia App (recommended for CLI use)

```bash
git clone <repo-url> JuliaProjectBootstrap
cd JuliaProjectBootstrap/JuliaProjectBootstrapCLI
julia --project=. -e 'using Pkg; Pkg.Apps.develop(path=pwd())'
```

Ensure `~/.julia/bin` is on your `PATH`:

```bash
export PATH="$HOME/.julia/bin:$PATH"
```

Add this line to `~/.bashrc` (or your shell's equivalent) to make it
permanent.

Verify the installation:

```bash
julia-project-bootstrap --version
```

### Without installing (run from source)

```bash
julia --project=JuliaProjectBootstrapCLI -m JuliaProjectBootstrapCLI --help
```

## Quick start

Create a new package in the current directory:

```bash
julia-project-bootstrap new ThermoCalc
```

Output:

```
Julia project created successfully:
/home/user/projects/ThermoCalc
```

By default a `.git/` directory is also initialized (AutoGit, since 0.5.0).
Use `--no-git` to skip that step.

The generated project has the following layout:

```
ThermoCalc/
├── .git/                  # AutoGit (unless --no-git)
├── .github/
│   └── workflows/
│       └── ci.yml         # GitHub Actions CI
├── Project.toml
├── README.md
├── .gitignore
├── src/
│   └── ThermoCalc.jl
├── test/
│   ├── Project.toml
│   └── runtests.jl
├── docs/
│   ├── Project.toml
│   ├── make.jl
│   └── src/
│       ├── index.md
│       └── api.md
├── benchmarks/
│   ├── Project.toml
│   └── runbenchmarks.jl
└── bin/
    └── thermocalc
```

Instantiate dependencies (creates the root `Manifest.toml` for the whole
workspace, including `test`, `docs`, and `benchmarks`):

```bash
cd ThermoCalc
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

> **Design tradeoff: one Workspace, one `Manifest.toml`.** Because
> `test`, `docs`, and `benchmarks` are members of the root Workspace,
> a single `Pkg.instantiate()` at the workspace root resolves
> dependencies for **all** of them. This installs `Documenter.jl` and
> `BenchmarkTools.jl` even if you only work on the package itself.
> The alternative — per-child `Manifest.toml` — would isolate the
> install cost but break the single-version guarantee that Workspaces
> provide. We chose the single Manifest; their artefacts remain
> isolated per environment, and none of these packages becomes a
> dependency of the root package.

Load the module:

```bash
julia --project=. -e 'using ThermoCalc; ThermoCalc.greet()'
# Hello from ThermoCalc!
```

Run the CLI:

```bash
./bin/thermocalc
# ThermoCalc started!
# Hello from ThermoCalc!
```

Run tests:

```bash
julia --project=. -e 'using Pkg; Pkg.test()'
```

Build the documentation:

```bash
julia --project=. -e 'using Pkg; Pkg.activate("docs"); include("docs/make.jl")'
# Open docs/build/index.html in a browser
```

Run benchmarks:

```bash
julia --project=. -e 'using Pkg; Pkg.activate("benchmarks"); include("benchmarks/runbenchmarks.jl")'
```

The generated `benchmarks/runbenchmarks.jl` benchmarks
`ThermoCalc.square(2)` via a named variable `x = 2` and `@benchmark
ThermoCalc.square($x)`, then prints `BENCHMARK_COMPLETED` when finished.

## What the generator produces

The generated project follows the modern Julia 1.13+ model:

- **Root `Project.toml`** declares name, UUID (generated automatically),
  version, `[compat] julia = "1.13"`, and a `[workspace]` section listing
  `test`, `docs`, and `benchmarks`. `Test`, `Documenter`, and
  `BenchmarkTools` are **never** added to root `[deps]` — this invariant
  is enforced by `verify_project`.
- **`test/Project.toml`** registers the parent package through `[sources]`
  (`ThermoCalc = {path = ".."}`) and `Test` as dependencies.
- **`docs/Project.toml`** registers `Documenter.jl` and the parent package
  through `[sources]`. Documentation is built via `docs/make.jl`, which
  calls `makedocs` with an explicit `Documenter.HTML` format:

  ```julia
  makedocs(
      sitename = "ThermoCalc.jl",
      modules  = [ThermoCalc],
      pages    = ["Home" => "index.md", "API" => "api.md"],
      remotes  = nothing,
      doctest  = true,
      format   = Documenter.HTML(
          edit_link = nothing,
          repolink  = nothing,
      ),
  )
  ```

  `edit_link` and `repolink` set to `nothing` let the docs build succeed
  in any project, including ones without a Git remote.

- **`benchmarks/Project.toml`** registers `BenchmarkTools.jl` and the
  parent package through `[sources]`. Benchmarks run via
  `benchmarks/runbenchmarks.jl`, which exercises `ThermoCalc.square(2)`
  with `@benchmark`. `BenchmarkTools` is never a dependency of the
  package itself — only of the isolated `benchmarks/` environment.
- **Legacy sections `[extras]` and `[targets]` are never generated.**
- **A single root `Manifest.toml`** is resolved by `Pkg.instantiate()` for
  the entire workspace. No per-child `Manifest.toml` is created.
- **`.gitignore`** covers `docs/build/`, `docs/Manifest.toml`,
  `benchmarks/Manifest.toml`, `test/Manifest.toml`, and common coverage
  artefacts.
- **`.git/`** is initialized by default (since 0.5.0). AutoGit skips
  initialization if `parent` is already inside a git worktree —
  preventing nested repositories — and is disabled entirely with
  `--no-git`. If `git` is not on `PATH`, AutoGit is skipped with a
  warning and the project is created without a `.git/`; the rest of the
  generated project is unaffected.
- **`.github/workflows/ci.yml`** is generated with a Julia version matrix
  (`'1.13'` and `'1'`) using `julia-actions/setup-julia@v2`,
  `julia-actions/cache@v1`, `julia-actions/julia-buildpkg@v1`, and
  `julia-actions/julia-runtest@v1`. The workflow runs on `push` to
  `main`/`master` and on every `pull_request`.
- **`bin/<name>`** is an ordinary Julia script that activates the local
  project. The native Julia Apps mechanism (`[apps]` and `Pkg.Apps`) is
  used by the generator's own CLI, but is not yet emitted into generated
  projects (planned for 0.6.0).
- **The generated module exports `greet()` and `square(x)`** — a small
  greeting for CLI demonstration and a trivial function to exercise the
  benchmark and doctest infrastructure out of the box.

## CLI reference

```
julia-project-bootstrap new <Name> [OPTIONS]
julia-project-bootstrap --version
julia-project-bootstrap --help
```

| Command / Option     | Description                                                |
| -------------------- | ---------------------------------------------------------- |
| `new <Name>`         | Create a new Julia package                                 |
| `--path <DIR>`       | Destination directory (default: current working directory) |
| `--version <SEMVER>` | Package version (default: `0.1.0`)                         |
| `--dry-run`          | Show what would be created without touching the filesystem |
| `--no-git`           | Skip `git init` in the generated project                   |
| `--version`          | Print the CLI version                                      |
| `-h, --help`         | Show usage                                                 |

Options that take a value (`--path`, `--version`) reject flag-like
arguments, so `--path --dry-run` is reported as an error rather than
silently consuming `--dry-run` as the path. Duplicate options are also
rejected (`--path a --path b` raises `ArgumentError`) as of 0.4.2; the
same rule applies to `--no-git --no-git`.

### Examples

```bash
# Default: create in the current directory, initialize git
julia-project-bootstrap new ThermoCalc

# Preview without creating anything (including the git mode)
julia-project-bootstrap new ThermoCalc --dry-run

# Custom destination and version, no git init
julia-project-bootstrap new ThermoCalc --path ~/projects --version 0.2.0 --no-git
```

### Project name rules

- Must be a valid Julia identifier: `^[A-Za-z][A-Za-z0-9_]*$`.
- Reserved Julia keywords are rejected.
- Existing directories are never overwritten.
- Error codes: `0` success, `1` generation error, `2` invalid arguments.

## Library API

The generator can also be used as a Julia library:

```julia
using JuliaProjectBootstrap

spec = ProjectSpec("ThermoCalc"; parent=pwd())
path = create_project(spec)
```

Exported symbols:

| Symbol                                                     | Purpose                                                    |
| ---------------------------------------------------------- | ---------------------------------------------------------- |
| `ProjectSpec(name; parent, version, uuid, initialize_git)` | Describe a project to create (0.5.0 adds `initialize_git`) |
| `validate_name(name)`                                      | Return `true` or throw `ArgumentError`                     |
| `validate_destination(path)`                               | Check that the destination can be created                  |
| `create_project(spec)`                                     | Write the project to disk and return its path              |
| `verify_project(spec)`                                     | Check an existing project for consistency                  |
| `parse_new_args(args)`                                     | Parse `new` arguments; throws `ArgumentError` on bad input |
| `version()`                                                | Return the library version                                 |

`ProjectSpec(initialize_git=false)` (equivalent to CLI `--no-git`) makes
`create_project` skip the AutoGit step; the resulting directory has no
`.git/`, but everything else is identical.

## Development

Clone the repository and run the test suite:

```bash
git clone <repo-url> JuliaProjectBootstrap
cd JuliaProjectBootstrap
julia --project=. -e 'using Pkg; Pkg.test()'
```

The default test suite (159 tests) covers:

- Name and destination validation.
- `ProjectSpec` construction, including the default `initialize_git=true`
  and the explicit `initialize_git=false`.
- CLI argument parsing — including rejection of flag-like values for
  `--path`/`--version`, rejection of duplicate options (including
  `--no-git --no-git`), parsing of `--no-git` itself, and the combined
  `--dry-run --no-git` case. All user-input errors raise
  `ArgumentError`; the test suite asserts the exact exception type.
- `CLI --version disambiguation`: the global `--version` prints the
  library version, while `new ... --version X` sets the generated
  package version.
- Integration: create a temporary project, load it in a separate Julia
  process, execute the generated CLI, verify the workspace configuration,
  confirm that `.github/workflows/ci.yml` exists with
  `julia-actions/setup-julia` and `'1.13'` in its matrix, and check the
  `docs` and `benchmarks` sub-environments in one consolidated
  `sub-environments` test (single `Pkg.instantiate`, then environment
  switching).
- `verify_project: workspace structure`: corrupts `[workspace]` in a
  generated `Project.toml` in three ways — missing `projects` key,
  string instead of array, and mixed-type array (`["test", 123]`) — and
  confirms `verify_project` fails each time with a clear message, then
  restores the file and confirms it passes again.
- `verify_project: dependency structure`: corrupts `[deps]` and
  `[sources]` in `test/Project.toml` in three ways — string instead of
  table for `[deps]`, string instead of table for a `[sources]` entry,
  and an empty `[sources]` entry missing `path` — and confirms
  `verify_project` fails each time with a clear message, then restores
  the file and confirms it passes.
- `Git init policy`: verifies AutoGit creates `.git/` in a clean
  directory, respects `initialize_git=false`, and skips `git init`
  when the parent is already inside an existing worktree (no nested
  `.git/`). Skipped if `git` is not on `PATH`.
- `Git init policy: git not on PATH`: overrides `PATH` with an empty
  directory, then verifies AutoGit emits `@warn "git not found in PATH"`,
  skips `git init`, and still produces a complete project without
  `.git/`.
- `CLI --no-git end-to-end`: runs `julia-project-bootstrap new X --no-git`
  as a subprocess and confirms `.git/` is not created — exercises the
  full `parse_new_args → ProjectSpec → create_project` chain and guards
  against a future rename of `opts.no_git`.
- `CLI --dry-run output`: runs `--dry-run` and `--dry-run --no-git`
  as subprocesses and verifies the preview names the project, shows a
  `git:` line, lists `src/<Name>.jl` and lowercase `bin/<name>`, and
  creates nothing on disk.
- `TEST_UUID` resolution: runs `Pkg.instantiate()` on a generated project
  to confirm the standard-library UUID is valid.

Two opt-in tests extend the default suite:

| Mode                                        | Tests   | Extra assertions                                                     |
| ------------------------------------------- | ------- | -------------------------------------------------------------------- |
| default                                     | **159** | —                                                                    |
| `JULIA_PROJECT_BOOTSTRAP_FULL_DOCS=1`       | **161** | `docs/build/` created + `index.html` present                         |
| `JULIA_PROJECT_BOOTSTRAP_FULL_BENCHMARKS=1` | **161** | `Benchmarking <Name>.square` printed + `BENCHMARK_COMPLETED` printed |
| both flags                                  | **163** | +4                                                                   |

> The counts assume `git` is on `PATH`. Without `git`, `Git init policy`
> (six checks) and `CLI --no-git end-to-end` (three checks) are skipped,
> giving **150 / 152 / 152 / 154**.

```bash
# Documentation build
JULIA_PROJECT_BOOTSTRAP_FULL_DOCS=1 julia --project=. -e 'using Pkg; Pkg.test()'

# Benchmark run
JULIA_PROJECT_BOOTSTRAP_FULL_BENCHMARKS=1 julia --project=. -e 'using Pkg; Pkg.test()'

# Both
JULIA_PROJECT_BOOTSTRAP_FULL_DOCS=1 \
JULIA_PROJECT_BOOTSTRAP_FULL_BENCHMARKS=1 \
julia --project=. -e 'using Pkg; Pkg.test()'
```

### Repository layout

```
JuliaProjectBootstrap/
├── Project.toml                  # package metadata and dependencies
├── Manifest.toml                 # resolved dependency versions
├── LICENSE                       # MIT license
├── release.jl                    # version bump helper
├── src/
│   ├── JuliaProjectBootstrap.jl  # public API
│   ├── Validation.jl
│   ├── ArgsParser.jl
│   ├── ProjectSpec.jl
│   ├── ProjectTemplates.jl       # includes .github/workflows/ci.yml template
│   ├── DependencyVerify.jl       # nested [deps] / [sources] validators
│   └── ProjectGenerator.jl       # create_project, verify_project, AutoGit
├── test/
│   ├── Project.toml
│   └── runtests.jl
└── JuliaProjectBootstrapCLI/
    ├── Project.toml
    └── src/
        └── JuliaProjectBootstrapCLI.jl
```

### Release workflow

Version bump, resolution, and the follow-up git commands are handled by
`release.jl`:

```bash
julia release.jl 0.5.0 "Development-ready projects" --test
```

The script:

- rejects duplicate flags (`--test --test`, `--allow-dirty --allow-dirty`)
  with `ArgumentError`-style usage errors, matching the CLI parser in
  `src/ArgsParser.jl`;
- requires that the working tree is clean (`--allow-dirty` bypasses this,
  with a warning listing the dirty files);
- requires that the new version is strictly greater than the current one;
- requires that the tag `vX.Y.Z` does not already exist — the script
  aborts otherwise;
- requires exactly one `const VERSION = v"..."` declaration in
  `src/JuliaProjectBootstrap.jl` before touching any file (guards
  against a damaged source file that would otherwise have both
  declarations rewritten);
- verifies that all files in `src/` are present and that
  `src/JuliaProjectBootstrap.jl` includes `DependencyVerify.jl` — fail
  early with a clear message instead of a raw `SystemError` from
  `Pkg.test()`;
- updates `Project.toml` (root and CLI), `const VERSION` in
  `src/JuliaProjectBootstrap.jl`, and runs `Pkg.resolve()` for all three
  environments;
- optionally runs the test suite (`--test`).

Git detection (since 0.4.2) distinguishes three states:

| State                         | Behaviour                                 |
| ----------------------------- | ----------------------------------------- |
| Inside a git worktree         | Full dirty-tree and tag-existence checks  |
| Git installed, not a worktree | Warning, checks skipped, release proceeds |
| Git not found in `PATH`       | Warning, checks skipped, release proceeds |

Only the recognized `not a git repository` message from `git rev-parse`
is classified as `:not_git`. Any other non-zero exit from `git rev-parse`
(e.g. corrupted `.git/`, permission errors) raises an exception with the
captured `stderr`, as does any `git status` failure inside a worktree.
Neither is ever silently treated as "clean" or "not a worktree".

The bump is **transactional**: a snapshot of the affected files (including
`Manifest.toml` and per-environment manifests if they exist) is taken
before any write. If backup creation itself fails part-way, the original
files are untouched and no rollback is attempted (since 0.4.2). If
`Pkg.resolve()` or the optional test run fails **after** a complete
backup, all files are restored to the pre-bump state. If the restore
itself fails (unlikely), the original error and the rollback error are
reported and **the backup directory is preserved for manual recovery**
(not deleted). User-input errors (missing version, bad semver, dirty
tree, existing tag, duplicate flag) print the message and usage without
a stack trace; internal invariant failures still raise exceptions with
full context.

The script does **not** create git commits or tags — those remain manual.

## Release notes

| Version   | Highlights                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| --------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **0.5.0** | AutoGit — safe `git init` in generated projects with worktree detection (`is_inside_git_worktree`) and `--no-git` opt-out; `ProjectSpec` gains `initialize_git::Bool = true` (**breaking:** the 4-argument positional constructor `ProjectSpec(name, dest, version, uuid)` now raises `MethodError` — append `true` as the fifth positional argument or use the keyword form, which is unchanged); `parse_new_args` accepts `--no-git` (duplicates rejected like any other option); `preview_project` reports the actual git outcome in `--dry-run` (four cases: initialize, `--no-git`, git not on PATH, inside existing worktree); GitHub Actions CI in generated projects (`.github/workflows/ci.yml`, matrix over Julia `1.13` and latest) |
| **0.4.3** | `verify_project` validates nested `[deps]` and `[sources]` structure in each sub-environment (`test`, `docs`, `benchmarks`) via two new helpers in `src/DependencyVerify.jl`. Corrupted or hand-edited TOML — a `[deps]` string, a `[sources]` entry as a string, or a `[sources]` entry missing `path` — now produces a clear `ErrorException` instead of `KeyError` / `MethodError`                                                                                                                                                                                                                                                                                                                                                          |
| **0.4.2** | `release.jl` skips rollback when backup creation itself fails (existing `Manifest.toml` no longer deleted); preserves backup directory on rollback failure; `git rev-parse` failures are classified — only the recognized `not a git repository` message is treated as `:not_git`, all other errors raise; `bump_source` requires exactly one `const VERSION` declaration; duplicate CLI flags rejected; `ArgsParser` rejects duplicate options; `verify_project` validates `[workspace]` table structure and `projects` array type (accepts `Vector{Any}` with string elements, rejects string, mixed-type array, and non-table)                                                                                                              |
| **0.4.1** | Release workflow hardening (`git worktree` detection, transactional bump with cleanup, usage errors without stack traces); `verify_project` enforces root-dep isolation; exact-exception tests; consolidated sub-environment tests; MIT license; troubleshooting guide                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| **0.4.0** | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl) as a Workspace member                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| **0.3.0** | Documentation environment (`docs/`, Documenter.jl) as a Workspace member                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| **0.2.0** | CLI options `--path`, `--version`, `--dry-run`; strict `verify_project`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| **0.1.0** | Package + Workspace + Tests + CLI                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |

## Troubleshooting

### `Package Pkg not found` when running a generated CLI inside `Pkg.test()`

`Pkg.test()` isolates the test environment by overriding `JULIA_LOAD_PATH`
without `@stdlib`. A subprocess started from within a test inherits this
restriction and cannot find `Pkg`. If you write your own tests that spawn
a Julia subprocess, unset the variable first:

```julia
withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
    read(`$(Base.julia_cmd()) --startup-file=no --project=... -e ...`, String)
end
```

The generated `bin/<name>` script itself is correct; the issue only
appears when it runs from inside a `Pkg.test` subprocess.

### `julia-project-bootstrap: command not found` after `Pkg.Apps.develop`

`Pkg.Apps.develop` places the shim in `~/.julia/bin`, which is not on
`PATH` by default. Either add it permanently:

```bash
echo 'export PATH="$HOME/.julia/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
```

or run from source instead:

```bash
julia --project=JuliaProjectBootstrapCLI -m JuliaProjectBootstrapCLI --help
```

### AutoGit created no `.git/` in the generated project

Three cases are silent, by design:

- `--no-git` was passed (or `ProjectSpec(initialize_git=false)` was used).
  The project is created without `.git/` — this is the intended opt-out.
- `git` is not on `PATH` in the calling shell. AutoGit emits a `@warn`
  and skips; the rest of the generated project is unaffected.
- `parent` is already inside an existing git worktree (e.g. generating
  `ThermoCalc/` inside an existing monorepo). AutoGit emits `@info`
  and skips, so no nested `.git/` is created. To force a nested
  repository anyway, run `git init` manually inside the generated
  directory after `new` returns.

### `verify_project` fails after manual edits

`verify_project` is strict by design — it checks file presence, UUID
matches, `[workspace]` membership and structure, `[sources]` paths, the
CLI executable bit, and (since v0.4.1) that `Test`/`Documenter`/`BenchmarkTools`
are absent from root `[deps]`. Since v0.4.2 it also verifies that
`[workspace]` is a table, that `projects` exists, and that it is an
array of strings (`Vector{Any}` with string elements is accepted;
strings, mixed-type arrays, and non-table `[workspace]` are rejected
with a clear `ErrorException` rather than a raw `KeyError` or
`MethodError`). Since v0.4.3 it validates nested `[deps]` and `[sources]`
in each sub-environment through `src/DependencyVerify.jl`: `[deps]` must
be a table, `[sources]` must be a table, each `[sources].<Name>` must be
a table, and `<Name>.path` must exist and equal `".."`. If you edited a
generated project and broke one of these invariants, the error message
names the exact file and condition. Re-run `create_project` in a fresh
directory if the project is not yet under version control.

Note: `verify_project` deliberately does **not** check for the presence
of `.git/`. A project generated with `--no-git`, or generated inside an
existing worktree, is still consistent and must pass `verify_project`
without complaint.

### Rollback of a failed `release.jl --test`

`release.jl` snapshots the affected files (`Project.toml`, `CLI/Project.toml`,
`src/JuliaProjectBootstrap.jl`, `Manifest.toml`, plus per-env manifests
if they exist) before writing. Two rollback cases are distinguished
since v0.4.2:

- **Backup incomplete** (a `cp` failed part-way): the original files
  were never modified; `restore!()` is **not** called, so an existing
  `Manifest.toml` that failed to copy is left intact (previously it was
  deleted by the cleanup loop).
- **Backup complete, then failure**: `restore!()` runs. If the restore
  itself fails (unlikely), both errors are reported and the backup
  directory is **preserved** so files can be recovered manually.

### `git` checks skipped

`release.jl` uses `git rev-parse --is-inside-work-tree` (after
`Sys.which("git")` to detect the binary). Three states are distinguished:

- Inside a worktree — full checks;
- Git installed but directory is not a worktree — skipped with a warning;
- Git not found in `PATH` — skipped with a warning.

Only the recognized `not a git repository` message from `git rev-parse`
is classified as `:not_git`. Any other non-zero exit — a corrupted
`.git/`, permission errors, unexpected git configuration — raises an
exception with the captured `stderr`; it is never silently classified as
"not a worktree" or "clean". The release still proceeds in the two
skipped states above — useful when developing outside version control,
but **not** recommended for released code.

### Slow first `Pkg.test()`

The first run downloads `Documenter.jl`, `BenchmarkTools.jl`, and their
artefacts (~5–15 s). Subsequent runs use the local depot and take ~15 s
for the full default suite. The opt-in `FULL_DOCS` / `FULL_BENCHMARKS`
suites add real `makedocs` / `@benchmark` runs on top of that.

## Roadmap

| Version        | Features                                                                                         |
| -------------- | ------------------------------------------------------------------------------------------------ |
| **0.1.0** ✅   | Package + Workspace + Tests + CLI                                                                |
| **0.2.0** ✅   | CLI options: `--path`, `--version`, `--dry-run`; strict `verify_project`                         |
| **0.3.0** ✅   | Documentation environment (`docs/`, Documenter.jl)                                               |
| **0.4.0** ✅   | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl)                                        |
| **0.4.1** ✅   | Release workflow hardening; license; troubleshooting                                             |
| **0.4.2** ✅   | Release workflow fixes; duplicate-option rejection; strict `[workspace]` validation              |
| **0.4.3** ✅   | `verify_project` hardening: nested `[deps]` / `[sources]` structure validation                   |
| **0.5.0-a** ✅ | AutoGit (safe `git init` with worktree detection; `--no-git` opt-out)                            |
| **0.5.0-b** ✅ | GitHub Actions CI in generated projects (`.github/workflows/ci.yml`, Julia 1.13 + latest matrix) |
| 0.6.0          | Application support: separate `app/` package, Julia Apps (`[apps]`, `@main`)                     |
| 0.7.0          | Project profiles (`--type package`, `--type cli`, `--type scientific`)                           |
| 1.0.0          | Full scientific and engineering project generator                                                |

## License

MIT — see [LICENSE](LICENSE).
