# JuliaProjectBootstrap.jl

**Modern Julia project generator** for Julia 1.13+.

**Latest release: v0.4.1** — see [Release notes](#release-notes) for details.

`JuliaProjectBootstrap.jl` creates Julia packages that follow the modern
project model: a package at the root, a `Workspace` with separate test,
documentation, and benchmarks environments, and a working CLI. It does
not reimplement Pkg — it orchestrates the official `Pkg` API to produce
a valid, reproducible project layout.

## Requirements

- Julia 1.13 or newer — required by both the generator and the projects
  it produces
- Git (optional — needed for `release.jl` checks and for versioning
  generated projects)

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

The generated project has the following layout:

```
ThermoCalc/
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
- **`bin/<name>`** is an ordinary Julia script that activates the local
  project. The native Julia Apps mechanism (`[apps]` and `Pkg.Apps`) is
  used by the generator's own CLI, but is not yet emitted into generated
  projects (planned for 0.5.0).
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
| `--version`          | Print the CLI version                                      |
| `-h, --help`         | Show usage                                                 |

Options that take a value (`--path`, `--version`) reject flag-like
arguments, so `--path --dry-run` is reported as an error rather than
silently consuming `--dry-run` as the path.

### Examples

```bash
# Default: create in the current directory
julia-project-bootstrap new ThermoCalc

# Preview without creating anything
julia-project-bootstrap new ThermoCalc --dry-run

# Custom destination and version
julia-project-bootstrap new ThermoCalc --path ~/projects --version 0.2.0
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

| Symbol                                     | Purpose                                                    |
| ------------------------------------------ | ---------------------------------------------------------- |
| `ProjectSpec(name; parent, version, uuid)` | Describe a project to create                               |
| `validate_name(name)`                      | Return `true` or throw `ArgumentError`                     |
| `validate_destination(path)`               | Check that the destination can be created                  |
| `create_project(spec)`                     | Write the project to disk and return its path              |
| `verify_project(spec)`                     | Check an existing project for consistency                  |
| `parse_new_args(args)`                     | Parse `new` arguments; throws `ArgumentError` on bad input |
| `version()`                                | Return the library version                                 |

## Development

Clone the repository and run the test suite:

```bash
git clone <repo-url> JuliaProjectBootstrap
cd JuliaProjectBootstrap
julia --project=. -e 'using Pkg; Pkg.test()'
```

The default test suite (114 tests) covers:

- Name and destination validation.
- `ProjectSpec` construction.
- CLI argument parsing — including rejection of flag-like values for
  `--path` and `--version`. All user-input errors raise `ArgumentError`;
  the test suite asserts the exact exception type.
- `CLI --version disambiguation`: the global `--version` prints the
  library version, while `new ... --version X` sets the generated
  package version.
- Integration: create a temporary project, load it in a separate Julia
  process, execute the generated CLI, verify the workspace configuration,
  and check the `docs` and `benchmarks` sub-environments in one
  consolidated `sub-environments` test (single `Pkg.instantiate`, then
  environment switching).
- `TEST_UUID` resolution: runs `Pkg.instantiate()` on a generated project
  to confirm the standard-library UUID is valid.

Two opt-in tests extend the default suite:

| Mode                                        | Tests   | Extra assertions                                                     |
| ------------------------------------------- | ------- | -------------------------------------------------------------------- |
| default                                     | **114** | —                                                                    |
| `JULIA_PROJECT_BOOTSTRAP_FULL_DOCS=1`       | **116** | `docs/build/` created + `index.html` present                         |
| `JULIA_PROJECT_BOOTSTRAP_FULL_BENCHMARKS=1` | **116** | `Benchmarking <Name>.square` printed + `BENCHMARK_COMPLETED` printed |
| both flags                                  | **118** | +4                                                                   |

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
│   ├── ProjectTemplates.jl
│   └── ProjectGenerator.jl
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
julia release.jl 0.4.1 "Release workflow hardening" --test
```

The script:

- requires that the working tree is clean (`--allow-dirty` bypasses this,
  with a warning listing the dirty files);
- requires that the new version is strictly greater than the current one;
- requires that the tag `vX.Y.Z` does not already exist — the script
  aborts otherwise;
- verifies that `const VERSION` exists before touching any file;
- updates `Project.toml` (root and CLI), `const VERSION` in
  `src/JuliaProjectBootstrap.jl`, and runs `Pkg.resolve()` for all three
  environments;
- optionally runs the test suite (`--test`).

The bump is **transactional**: a snapshot of the affected files (including
`Manifest.toml` and per-environment manifests if they exist) is taken
before any write; if `Pkg.resolve()` or the optional test run fails, all
files are restored to the pre-bump state. If the restore itself fails
(unlikely), both the original error and the rollback error are reported
and the backup directory is preserved for manual recovery. User-input
errors (missing version, bad semver, dirty tree, existing tag) print
the message and usage without a stack trace; internal invariant failures
still raise exceptions with full context.

The script does **not** create git commits or tags — those remain manual.

## Release notes

| Version   | Highlights                                                                                                                                                                                                                                                             |
| --------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **0.4.1** | Release workflow hardening (`git worktree` detection, transactional bump with cleanup, usage errors without stack traces); `verify_project` enforces root-dep isolation; exact-exception tests; consolidated sub-environment tests; MIT license; troubleshooting guide |
| **0.4.0** | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl) as a Workspace member                                                                                                                                                                                        |
| **0.3.0** | Documentation environment (`docs/`, Documenter.jl) as a Workspace member                                                                                                                                                                                               |
| **0.2.0** | CLI options `--path`, `--version`, `--dry-run`; strict `verify_project`                                                                                                                                                                                                |
| **0.1.0** | Package + Workspace + Tests + CLI                                                                                                                                                                                                                                      |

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

### `verify_project` fails after manual edits

`verify_project` is strict by design — it checks file presence, UUID
matches, `[workspace]` membership, `[sources]` paths, the CLI executable
bit, and (since v0.4.1) that `Test`/`Documenter`/`BenchmarkTools` are
absent from root `[deps]`. If you edited a generated project and broke
one of these invariants, the error message names the exact file and
condition. Re-run `create_project` in a fresh directory if the project
is not yet under version control.

### Rollback of a failed `release.jl --test`

`release.jl` snapshots the affected files (`Project.toml`, `CLI/Project.toml`,
`src/JuliaProjectBootstrap.jl`, `Manifest.toml`, plus per-env manifests
if they exist) before writing. If `Pkg.resolve()` or `Pkg.test()` fails,
the files are restored from the snapshot. If the restore itself fails
(unlikely), the original error is re-thrown together with the rollback
error and the backup directory is kept for manual recovery.

### `git` checks skipped

`release.jl` uses `git rev-parse --is-inside-work-tree`. If git is not
installed or the directory is not a git worktree, the dirty-tree and
tag-existence checks are skipped with a warning. The release still
proceeds — this is useful when developing outside version control, but
**not** recommended for released code.

### Slow first `Pkg.test()`

The first run downloads `Documenter.jl`, `BenchmarkTools.jl`, and their
artefacts (~5–15 s). Subsequent runs use the local depot and take ~15 s
for the full default suite. The opt-in `FULL_DOCS` / `FULL_BENCHMARKS`
suites add real `makedocs` / `@benchmark` runs on top of that.

## Roadmap

| Version      | Features                                                                 |
| ------------ | ------------------------------------------------------------------------ |
| **0.1.0** ✅ | Package + Workspace + Tests + CLI                                        |
| **0.2.0** ✅ | CLI options: `--path`, `--version`, `--dry-run`; strict `verify_project` |
| **0.3.0** ✅ | Documentation environment (`docs/`, Documenter.jl)                       |
| **0.4.0** ✅ | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl)                |
| **0.4.1** ✅ | Release workflow hardening; license; troubleshooting                     |
| 0.5.0        | Julia Apps in generated projects; Git init; GitHub Actions               |
| 0.6.0        | Project profiles (`--type package`, `--type cli`, `--type scientific`)   |
| 1.0.0        | Full scientific and engineering project generator                        |

## License

MIT — see [LICENSE](LICENSE).
