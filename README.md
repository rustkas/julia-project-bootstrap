# JuliaProjectBootstrap.jl

**Modern Julia project generator** for Julia 1.13+.

**Latest release: v1.0.0** — see [Release notes](#release-notes) for details.

`JuliaProjectBootstrap.jl` creates Julia projects that follow the modern
project model: a package at the root, a `Workspace` with separate test,
documentation, benchmarks, and (optionally) application environments, and
a working CLI. The generated library and the generated CLI are **separate
packages**: the library lives in `src/`, the application lives in `app/`.
The generator does not reimplement Pkg — it orchestrates the official
`Pkg` API to produce a valid, reproducible project layout.

Since **0.7.0** the set of environments is configurable via **project
profiles** (`:full`, `:package`, `:scientific`, `:cli`) or explicit
`--env` selections. The default (`:full`) reproduces the 0.6.0 layout
exactly.

Since **0.9.0** the project can additionally carry a **scaffold** —
plain project directories for research work (`experiments/`, `data/`,
`results/`) — selected via `--scaffold scientific`. Scaffold directories
are **not** Pkg environments: they have no `Project.toml` and never
appear in `[workspace].projects`.

Since **0.9.1** the library provides `load_spec(path)` to build a
`ProjectSpec` for an **existing** project on disk, so `verify_project`
can be called from outside the generator.

## Requirements

- Julia 1.13 or newer — required by both the generator and the projects
  it produces
- Git (optional — used by `release.jl` for working-tree / tag checks and
  by `create_project` for AutoGit; generated projects still work without
  a `.git/` when `--no-git` is passed or when `git` is not installed)

The generator itself has **no third-party dependencies** — only Julia
standard libraries (`Pkg`, `TOML`, `UUIDs`). Generated projects declare
their own dependencies per environment: `Test` for `test/`,
`Documenter.jl` for `docs/`, `BenchmarkTools.jl` for `benchmarks/`. No
manual installation is required: `Pkg` resolves and installs the
dependencies of each environment on demand.

> **Workspace instantiation is required before running the CLI.** The
> generated `bin/<name>` activates the `app/` subproject, and `using
<Name>` inside the CLI is resolved through `[sources].path = ".."` —
> that requires the root `Manifest.toml`. Run
> `julia --project=. -e 'using Pkg; Pkg.instantiate()'` once at the
> project root before `./bin/<name>` or `julia --project=app -m
<Name>CLI`.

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
permanent. Verify the installation:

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

By default a `.git/` directory is initialized (AutoGit, since 0.5.0),
and the `:full` profile is used (since 0.7.0) — an `app/` subproject
with a CLI, plus `test/`, `docs/`, and `benchmarks/`. Use `--no-git`,
`--no-app`, `--profile`, `--env`, or `--scaffold` to customize the
result (see [Project profiles](#project-profiles) and
[Project scaffold](#project-scaffold)).

The generated project (`:full` profile) has the following layout:

```
ThermoCalc/
├── .git/                       # AutoGit (unless --no-git)
├── .github/
│   └── workflows/
│       └── ci.yml
├── Project.toml
├── README.md
├── .gitignore
├── src/
│   └── ThermoCalc.jl           # library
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
├── app/                        # CLI application (unless --no-app)
│   ├── Project.toml
│   └── src/
│       └── ThermoCalcCLI.jl    # @main entry point
└── bin/
    └── thermocalc
```

Smaller profiles produce subsets of this layout (see
[Project profiles](#project-profiles)), and the scientific scaffold is
selected separately (see [Project scaffold](#project-scaffold)).

Instantiate the workspace once at the root. This resolves dependencies for
**all** members (`test`, `docs`, `benchmarks`, `app`) and creates one root
`Manifest.toml`:

```bash
cd ThermoCalc
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

> **Design tradeoff: shared workspace, shared `Manifest.toml`.** Because
> `test`, `docs`, `benchmarks`, and `app` are members of the root
> `Workspace`, `Pkg` resolves their dependencies **together** from the
> root project and writes a single root `Manifest.toml` covering all
> members. The tradeoff is that instantiating the workspace from the
> root also pulls in development dependencies such as `Documenter.jl`
> and `BenchmarkTools.jl` even if you only work on the library.
> Auxiliary packages never become dependencies of the root package —
> their artefacts stay isolated per environment.

The root package is independently usable as a Julia library:

```julia
using ThermoCalc

ThermoCalc.greet()          # Hello from ThermoCalc!
result = ThermoCalc.square(12)
println(result)             # 144
```

The CLI application in `app/` is optional and does not change the
library API.

Run the CLI — **two direct invocations** after instantiation:

```bash
# 1. Wrapper script (activates app/ automatically)
./bin/thermocalc

# 2. Native -m invocation against the app/ subproject
julia --project=app -m ThermoCalcCLI
```

Both produce:

```
ThermoCalc started!
Hello from ThermoCalc!
```

Run tests, build the documentation, and run benchmarks:

```bash
julia --project=. -e 'using Pkg; Pkg.test()'
julia --project=. -e 'using Pkg; Pkg.activate("docs"); include("docs/make.jl")'
julia --project=. -e 'using Pkg; Pkg.activate("benchmarks"); include("benchmarks/runbenchmarks.jl")'
```

### Installing the generated CLI as a Julia App (experimental)

The generated `app/Project.toml` contains an `[apps]` entry for the
**experimental** Julia Apps mechanism in Julia 1.13. Installation is
optional and separate from direct launch. It requires the `Pkg.Apps`
API and is not yet validated on a clean Julia 1.13 install — treat it
as a preview, not as the primary workflow:

```bash
cd app
julia --project=. -e 'using Pkg; Pkg.Apps.develop(path=pwd())'
cd ..

export PATH="$HOME/.julia/bin:$PATH"
thermocalc
```

Both `./bin/thermocalc` and `julia --project=app -m ThermoCalcCLI`
remain the recommended ways to run the CLI; the Julia App installation
is an additive convenience.

## Project profiles

Since 0.7.0, the set of environments generated is selected by a
**profile** (a named preset over the four environments `test`, `docs`,
`benchmarks`, `app`) or by explicit `--env` flags. `:test` is
**mandatory** in every project — a Julia package without tests is
out of scope for this generator.

| Profile               | `:test` | `:docs` | `:benchmarks` | `:app` | Typical use case                                  |
| --------------------- | ------- | ------- | ------------- | ------ | ------------------------------------------------- |
| `:full` (**default**) | ✓       | ✓       | ✓             | ✓      | 0.6.0 behavior; everything on                     |
| `:package`            | ✓       | —       | —             | —      | Library / reusable API, no extra tooling          |
| `:scientific`         | ✓       | ✓       | ✓             | —      | Computational research: docs + benchmarks, no CLI |
| `:cli`                | ✓       | —       | —             | ✓      | Standalone application / utility with a CLI       |

The four profiles are kept as a curated short list rather than a
combinatorial flag set. For combinations not covered by a profile, pass
explicit environments:

```bash
# test + docs only
julia-project-bootstrap new X --env test --env docs

# test + app only (same as :cli)
julia-project-bootstrap new X --env test --env app
```

`--env` overrides `--profile`; `--no-app` subtracts `:app` from the
resolved set. `--no-app` is therefore equivalent to "take the profile,
remove `:app`". On the `:full` profile, `--no-app` gives the same
result as `--profile scientific`.

From the library:

```julia
# by profile
spec = ProjectSpec("X"; parent=pwd(), profile=:scientific)

# by explicit environments (overrides profile)
spec = ProjectSpec("X"; parent=pwd(), environments=Set([:test, :docs]))
```

## Project scaffold

Since 0.9.0, `scaffold` adds an optional plain-directory structure for
research or engineering work. It is **orthogonal** to `profile` and
`environments` — any combination is valid, and scaffold directories
never appear in `[workspace].projects`.

| Scaffold              | Added directories                                                             |
| --------------------- | ----------------------------------------------------------------------------- |
| `:none` (**default**) | —                                                                             |
| `:scientific`         | `experiments/`, `data/`, `results/` (with READMEs, plus `results/.gitignore`) |

The `:scientific` scaffold is a starting structure for computational
research: experiment scripts, input data, and computed outputs. It adds
no dependencies and no artificial example scripts — the README files
document conventions only.

```bash
# library + test + docs + benchmarks + experiments/data/results
julia-project-bootstrap new X --scaffold scientific

# combine with a profile or explicit envs
julia-project-bootstrap new X --profile package --scaffold scientific
julia-project-bootstrap new X --env test --env docs --scaffold scientific
```

From the library:

```julia
spec = ProjectSpec("X"; parent=pwd(), scaffold=:scientific)
```

`scaffold` is **not** a Pkg environment: `experiments/`, `data/`, and
`results/` are ordinary project directories, and `verify_project`
checks them separately from the workspace members.

## Generated project architecture

The generated project separates **library** and **application** into
distinct packages. Which parts are present depends on the profile (or
explicit `environments` set) and the scaffold:

```
ThermoCalc/                  Root package + Workspace
├── Project.toml
├── src/ThermoCalc.jl        Library — reusable API            (always)
├── test/                    Test environment                  (:test)
├── docs/                    Documentation environment         (:docs)
├── benchmarks/              Benchmarks environment            (:benchmarks)
├── app/                     CLI application (separate package) (:app)
│   ├── Project.toml         [deps] [sources] [apps]
│   └── src/ThermoCalcCLI.jl @main entry point
├── experiments/             Research scripts                  (scaffold=:scientific)
├── data/                    Input data                        (scaffold=:scientific)
├── results/                 Computed results                  (scaffold=:scientific)
└── bin/thermocalc           Launcher delegating to the CLI    (always)
```

| Part                                | Role                                                                                                                                                        |
| ----------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `src/`                              | Library — pure Julia API; `using ThermoCalc` from other packages                                                                                            |
| `app/`                              | Application — CLI entry point; depends on the library via `[sources].path = ".."`                                                                           |
| `bin/<name>`                        | Executable launcher — activates `app/` and calls `<Name>CLI.main` if `:app` is present; otherwise activates the root project and calls the library directly |
| `test/`, `docs/`, `benchmarks/`     | Auxiliary development environments, each with its own `Project.toml`                                                                                        |
| `experiments/`, `data/`, `results/` | Plain directories (not Pkg environments) — present only with `scaffold=:scientific`                                                                         |

Three distinct concepts are kept separate:

- **Julia package** — the library at the root (`src/`).
- **Julia application** — the CLI as a separate package in `app/`.
- **Julia App** — the experimental `[apps]` + `Pkg.Apps` mechanism that
  installs a package as an executable command. The generated
  `app/Project.toml` declares `[apps]` so this mechanism _can_ be used,
  but `bin/<name>` and `julia -m` remain the primary, non-experimental
  ways to run the CLI.

With `--no-app` (or `--profile scientific`, or `--profile package`),
the `app/` directory is not created, `"app"` is not listed in
`[workspace].projects`, and `bin/<name>` falls back to the 0.5.0
behavior (activates the root project, uses the library directly).

## What the generator produces

The generated project follows the modern Julia 1.13+ model:

- **Root `Project.toml`** declares name, UUID (generated automatically),
  version, `[compat] julia = "1.13"`, and a `[workspace]` section listing
  exactly the environments in `spec.environments` (in canonical order
  `test, docs, benchmarks, app`). `Test`, `Documenter`, and
  `BenchmarkTools` are **never** added to root `[deps]` — this invariant
  is enforced by `verify_project`.
- **`test/Project.toml`** (if `:test in environments`) registers the
  parent package through `[sources]` (`ThermoCalc = {path = ".."}`) and
  `Test` as dependencies.
- **`docs/Project.toml`** (if `:docs in environments`) registers
  `Documenter.jl` and the parent package through `[sources]`.
  Documentation is built via `docs/make.jl`, which calls `makedocs`
  with an explicit `Documenter.HTML` format; `edit_link` and
  `repolink` are `nothing` so the docs build succeeds in any project,
  including ones without a Git remote.
- **`benchmarks/Project.toml`** (if `:benchmarks in environments`)
  registers `BenchmarkTools.jl` and the parent package through
  `[sources]`. `BenchmarkTools` is never a dependency of the package
  itself.
- **`app/Project.toml`** (if `:app in environments`, since 0.6.0)
  declares `name = "<Name>CLI"`, a deterministic UUID derived from the
  root package (`uuid5(root_uuid, "<Name>CLI")`), the same `version`
  as the root package, `[deps]` and `[sources]` for the parent package
  (`<Name> = {path = ".."}`), and `[apps]` with a single entry
  `<lowercase(name)> = {}` that registers the executable command.
- **`app/src/<Name>CLI.jl`** (if `:app in environments`, since 0.6.0)
  is a separate module `<Name>CLI` that `using <Name>` and defines the
  `@main` entry point. The library's `src/<Name>.jl` never contains
  `@main`, keeping the library and the application cleanly separated.
- **Scaffold directories** (if `scaffold === :scientific`, since 0.9.0):
  `experiments/README.md`, `data/README.md`, `results/README.md`, and
  `results/.gitignore`. These are plain project directories — no
  `Project.toml` and no entry in `[workspace].projects`.
  `results/.gitignore` ignores generated results by default but keeps
  `README.md` and `.gitignore` under version control. `experiments/`
  and `data/` have no default `.gitignore` — small inputs and
  experiment scripts are expected to be versioned; large inputs should
  use Git LFS or an external reference, as documented in
  `data/README.md`.
- **Legacy sections `[extras]` and `[targets]` are never generated.**
- **A shared root `Manifest.toml`** is used to resolve dependencies for
  the Workspace members. Normal workspace instantiation is performed
  from the root project.
- **`.gitignore`** covers `docs/build/`, `docs/Manifest.toml`,
  `benchmarks/Manifest.toml`, `test/Manifest.toml`, `app/Manifest.toml`,
  and common coverage artefacts.
- **`.git/`** is initialized by default (since 0.5.0). AutoGit skips
  initialization if `parent` is already inside a git worktree — and is
  disabled entirely with `--no-git`. If `git` is not on `PATH`, AutoGit
  is skipped with a warning. **AutoGit does not create an initial
  commit** — that is left to you, so the first commit message and any
  pre-commit hooks are yours to control.
- **`.github/workflows/ci.yml`** is generated with a Julia version matrix
  (`'1.13'` and `'1'`) using `julia-actions/setup-julia@v2`,
  `julia-actions/cache@v1`, `julia-actions/julia-buildpkg@v1`, and
  `julia-actions/julia-runtest@v1`. Runs on `push` to `main`/`master` and
  on every `pull_request`.
- **`bin/<name>`** is a wrapper script. If `:app in environments`
  (default in `:full` and `:cli` profiles, since 0.6.0) it activates
  `app/` and delegates to `<Name>CLI.main(ARGS)`; otherwise it
  activates the root project and calls the library directly (0.5.0
  behavior). The script is executable (`chmod 0o755`; no-op on Windows)
  in both modes. `bin/<name>` is a Unix-oriented launcher — on Windows
  use `julia --project=app -m <Name>CLI` instead. Cross-platform CI
  for native `julia -m` portability is planned for the 1.0.0 release.
- **The generated module defines `greet()` and `square(x)`** — a small
  greeting for CLI demonstration and a trivial function to exercise the
  benchmark and doctest infrastructure.

## CLI reference

```
julia-project-bootstrap new <Name> [OPTIONS]
julia-project-bootstrap --version
julia-project-bootstrap --help
```

| Command / Option     | Description                                                                                                     |
| -------------------- | --------------------------------------------------------------------------------------------------------------- |
| `new <Name>`         | Create a new Julia package                                                                                      |
| `--path <DIR>`       | Destination directory (default: current working directory)                                                      |
| `--version <SEMVER>` | Package version (default: `0.1.0`)                                                                              |
| `--profile <NAME>`   | Project profile: `full` (default), `package`, `scientific`, `cli`                                               |
| `--env <NAME>`       | Add an environment to the generated set: `test`, `docs`, `benchmarks`, `app`. Repeatable. Overrides `--profile` |
| `--scaffold <NAME>`  | Project scaffold: `none` (default), `scientific`. Orthogonal to `--profile` / `--env`.                          |
| `--dry-run`          | Show what would be created without touching the filesystem                                                      |
| `--no-git`           | Skip `git init` in the generated project                                                                        |
| `--no-app`           | Subtract `:app` from the resolved environment set                                                               |
| `--version`          | Print the CLI version                                                                                           |
| `-h, --help`         | Show usage                                                                                                      |

Options that take a value (`--path`, `--version`, `--profile`, `--env`,
`--scaffold`) reject flag-like arguments, so `--path --dry-run` is
reported as an error rather than silently consuming `--dry-run` as the
path. Duplicate `--path`/`--version`/`--profile`/`--scaffold`/`--dry-run`/`--no-git`/`--no-app`
options are rejected (`--path a --path b` raises `ArgumentError`) as of
0.4.2; `--env` is deliberately repeatable.

### Examples

```bash
# Default: :full profile — library + test + docs + benchmarks + app/ + git
julia-project-bootstrap new ThermoCalc

# Preview without creating anything (shows profile, envs, scaffold, git: and app: outcomes)
julia-project-bootstrap new ThermoCalc --dry-run

# Package-only: library + test, no extra tooling, no CLI
julia-project-bootstrap new ThermoCalc --profile package

# Scientific: library + test + docs + benchmarks, no CLI
julia-project-bootstrap new ThermoCalc --profile scientific

# Scientific + research scaffold (experiments/, data/, results/)
julia-project-bootstrap new ThermoCalc --profile scientific --scaffold scientific

# CLI utility: library + test + app, no docs/benchmarks
julia-project-bootstrap new ThermoCalc --profile cli

# Explicit environment selection (overrides profile)
julia-project-bootstrap new ThermoCalc --env test --env docs

# 0.6.0-compatible: full profile minus app
julia-project-bootstrap new ThermoCalc --no-app
```

With `--profile package` (or `--profile scientific`, `--profile cli`),
the generated project has the corresponding subset of directories and
`bin/<name>` uses the root-project form. See
[Project profiles](#project-profiles). The scientific scaffold is
independent of the profile — see [Project scaffold](#project-scaffold).

### Project name rules

- Must be a valid Julia identifier: `^[A-Za-z][A-Za-z0-9_]*$`.
- Reserved Julia keywords are rejected.
- Existing directories are never overwritten.
- Error codes: `0` success, `1` generation error, `2` invalid arguments.

## Library API

The generator can also be used as a Julia library:

```julia
using JuliaProjectBootstrap

# By profile (default :full)
spec = ProjectSpec("ThermoCalc";
                   parent=pwd(),
                   version=v"0.1.0",
                   initialize_git=true,
                   profile=:scientific,
                   scaffold=:scientific)
path = create_project(spec)

# By explicit environments (overrides profile)
spec = ProjectSpec("ThermoCalc";
                   parent=pwd(),
                   environments=Set([:test, :docs]),
                   scaffold=:scientific)
```

Exported symbols:

| Symbol                                                                                      | Purpose                                                        |
| ------------------------------------------------------------------------------------------- | -------------------------------------------------------------- |
| `ProjectSpec(name; parent, version, uuid, initialize_git, profile, environments, scaffold)` | Describe a project to create                                   |
| `load_spec(path)`                                                                           | Build a `ProjectSpec` for an existing project on disk (0.9.1)  |
| `PROFILES::ProfileRegistry`                                                                 | Read-only registry of named profiles                           |
| `validate_name(name)`                                                                       | Return `true` or throw `ArgumentError`                         |
| `validate_destination(path)`                                                                | Check that the destination can be created                      |
| `validate_profile(profile::Symbol)`                                                         | Return `true` or throw `ArgumentError` for an unknown profile  |
| `validate_environments(envs::AbstractSet{Symbol})`                                          | Return `true` or throw `ArgumentError` for an invalid set      |
| `validate_scaffold(scaffold::Symbol)`                                                       | Return `true` or throw `ArgumentError` for an unknown scaffold |
| `create_project(spec)`                                                                      | Write the project to disk and return its path                  |
| `verify_project(spec)`                                                                      | Structurally check an existing project for consistency         |
| `parse_new_args(args)`                                                                      | Parse `new` arguments; throws `ArgumentError` on bad input     |
| `version()`                                                                                 | Return the library version                                     |

`PROFILES[:name]` returns a **fresh** `Set{Symbol}` on every access, so
mutating the result does not affect the registry. Reassigning
(`PROFILES[:name] = ...`) or deleting (`delete!(PROFILES, :name)`) an
entry raises `MethodError`.

Note: mutating `spec.environments` **does** affect subsequent
`create_project` / `verify_project` calls on the same spec — those
operations re-validate `environments` and reject a spec missing
`:test` or containing an unknown entry with `ArgumentError`.

`ProjectSpec(profile=:package)` / `ProjectSpec(environments=Set([:test]))`
skip the `docs/`, `benchmarks/`, and `app/` subprojects; the resulting
directory has none of those, and `[workspace].projects` does not list
them. `ProjectSpec(scaffold=:scientific)` additionally creates the plain
directories `experiments/`, `data/`, and `results/` — independent of the
environment set.

### Verifying an existing project

The keyword `ProjectSpec(...)` constructor is for **creating** a new
project: it calls `validate_destination` and rejects an already-existing
path. To verify an existing project on disk, build the spec with
`load_spec(path)`:

```julia
using JuliaProjectBootstrap

spec = load_spec("/path/to/existing/project")
verify_project(spec)   # => true, or throws on the first violated invariant
```

`load_spec` reads `Project.toml` and the presence of scaffold directories
from the project itself; it does not accept `parent`/`version`/`uuid`
arguments because those are read from `Project.toml`. It also does not
validate the project — that is `verify_project`'s job. If a project is
corrupted, `load_spec` may succeed (with `environments` reflecting what
is currently in `[workspace].projects`), and `verify_project` will throw
on the first deviation.

> **Important:** `load_spec` and `verify_project` belong to the
> `JuliaProjectBootstrap` package. To call them from a shell, activate
> the **generator's** project (`--project=/path/to/JuliaProjectBootstrap`),
> not the generated project's. The generated project's `Project.toml`
> does not list `JuliaProjectBootstrap` as a dependency. See the
> troubleshooting entry below.

> **Breaking change in 0.7.0:** `ProjectSpec` has **seven** positional
> fields: `name`, `destination`, `version`, `uuid`, `initialize_git`,
> `profile`, `environments`. The 0.6.0 six-argument positional
> constructor `ProjectSpec(name, dest, version, uuid, init_git,
init_app)` raises `MethodError`. The keyword form is the
> recommended API and has been stable across 0.5.0 → 0.8.0 except for
> the added `profile` / `environments` kwargs.
>
> **Breaking change in 0.9.0:** `ProjectSpec` has **eight** positional
> fields — `scaffold` was added at the end. The 0.8.0 seven-argument
> positional constructor now raises `MethodError`. The keyword form has
> been extended with an optional `scaffold=:none`; existing keyword
> calls continue to work unchanged. The positional constructor is not
> recommended for external use.

## Development

Clone the repository and run the test suite:

```bash
git clone <repo-url> JuliaProjectBootstrap
cd JuliaProjectBootstrap
julia --project=. -e 'using Pkg; Pkg.test()'
```

The default test suite (527 tests) covers:

- Name and destination validation.
- Profile, environment, and scaffold validation (`validate_profile`,
  `validate_environments`, `validate_scaffold`, the `PROFILES` registry).
- `PROFILES: mutation-resistant registry`: `PROFILES[:k]` returns a
  fresh `Set{Symbol}` on every access; `push!(PROFILES[:k], ...)`
  mutates only that copy; `PROFILES[:k] = ...` and
  `delete!(PROFILES, :k)` raise `MethodError`; iteration yields
  `Pair{Symbol,Set{Symbol}}`.
- `ProjectSpec` construction — profile presets, `environments`
  override, rejection of unknown profiles and invalid sets.
- `ProjectSpec: scaffold field`: default `:none`, explicit
  `:scientific`, rejection of unknown values, orthogonality to `profile`
  and `environments`.
- `ProjectSpec: no aliasing to PROFILES / caller set`: mutating
  `spec.environments` does not leak into `PROFILES` or into the
  caller-provided `Set`. (`ProjectSpec.environments` remains a mutable
  `Set{Symbol}` — full immutability is deferred to a later breaking
  release.)
- `load_spec`: round-trip create→load→verify for both `:none` and
  `:scientific`; `ArgumentError` on nonexistent path and on directory
  without `Project.toml`; `ErrorException` on corrupt `Project.toml`
  (missing required key); unknown entries in `[workspace].projects`
  are dropped from `environments` and later flagged by
  `verify_project`.
- CLI argument parsing — rejection of flag-like values for
  `--path`/`--version`/`--profile`/`--env`/`--scaffold`, rejection of
  duplicate options (including `--no-git --no-git`,
  `--no-app --no-app`, `--scaffold a --scaffold b`), `--env`
  repeatability and deduplication, `--env` overriding `--profile`.
  All user-input errors raise `ArgumentError`.
- `CLI --version disambiguation`: the global `--version` prints the
  library version, while `new ... --version X` sets the generated
  package version.
- `Integration: create and verify`: creates a `:full` project,
  instantiates the workspace, verifies the file tree (including
  `app/`), every `Project.toml`, the GitHub Actions workflow, and runs
  the generated `bin/<name>`.
- `Integration: profile {package,scientific,cli}` and
  `Integration: profile matrix`: each profile produces exactly its
  environment subset, `verify_project` passes, and the file tree
  matches `spec.environments`.
- `Integration: scaffold scientific`, `Integration: scaffold none
(default)`, `Integration: scaffold scientific + :package`: file
  trees match the scaffold setting, and `[workspace].projects` is
  unchanged by the scaffold.
- `verify_project: workspace structure`, `verify_project: root
Project.toml structure`, `verify_project: workspace duplicates`,
  and `verify_project: workspace exact membership and order`:
  corrupt `[workspace]`, root `[deps]`, and root `Project.toml`
  (`name`/`uuid`/`version` missing or with wrong type, duplicate
  entries, absolute paths, `..` components, unexpected extra entries,
  non-canonical order) and confirm `verify_project` fails each time
  with a clear message, then restores the file and confirms it passes.
- `verify_project: scaffold scientific` and `verify_project: scaffold
none rejects stray dirs`: a removed scaffold file fails with a clear
  "Missing expected file" message; a stray scaffold directory on a
  `:none` project fails with "Unexpected ... directory (scaffold is
  none)".
- `verify_project: unexpected env` and `verify_project: missing env`:
  the environment set in `spec.environments` must match the file tree
  exactly — an unexpected `docs/` on a `:package` project or a missing
  `docs/` on a `:full` project fails.
- `verify_project: app structure`: corrupt `app/Project.toml` (`name`
  mismatch, `[apps]` missing, `[apps]` without the CLI key,
  `[apps][<cli>]` as a string, `[sources]` without the parent entry)
  and confirm `verify_project` fails, then restores and passes.
- `App: run end-to-end`: instantiates the generated workspace, then
  runs `julia --project=app -m <Name>CLI` and asserts the output. This
  is the **functional** check of the `@main` entry point.
- `App: bin fallback`, `App: bin fallback (no app)`: same through
  `bin/<name>` in `:full` and `:scientific` profiles.
- `App: --no-app`: asserts no `app/` directory and no `"app"` in
  `[workspace].projects` for the `:scientific` profile.
- `CLI: --profile`, `CLI: --env`, `CLI: --env overrides --profile`,
  `CLI: --no-app with --profile`: end-to-end CLI invocations confirm
  that the flags reach `create_project` and produce the expected
  file trees.
- `CLI: unknown --profile/--env`: invalid values exit non-zero and
  leave no directory behind.
- `CLI: --scaffold`: `--scaffold scientific` reaches `create_project`
  and produces the four scaffold files; default is `:none`; invalid
  values exit non-zero with no directory behind; dry-run output
  includes `scaffold: scientific` and the four files.
- `CLI --no-app end-to-end`, `CLI --no-git end-to-end`: run `new X
--no-app --no-git` and verify the flags reach `create_project`.
- `CLI --dry-run output`: verifies `profile:`, `envs:`, `scaffold:`,
  `git:` and `app:` lines and that nothing is created on disk.
- `TEST_UUID` resolution: runs `Pkg.instantiate()` on a generated
  project to confirm the standard-library UUID is valid.

> **Test counts.** The numbers below refer to individual `@test`
> results reported by Julia's `Test` framework, not to the number of
> `@testset` blocks.

Two opt-in tests extend the default suite:

| Mode                                        | Tests   | Extra assertions                                                     |
| ------------------------------------------- | ------- | -------------------------------------------------------------------- |
| default                                     | **527** | —                                                                    |
| `JULIA_PROJECT_BOOTSTRAP_FULL_DOCS=1`       | **529** | `docs/build/` created + `index.html` present                         |
| `JULIA_PROJECT_BOOTSTRAP_FULL_BENCHMARKS=1` | **529** | `Benchmarking <Name>.square` printed + `BENCHMARK_COMPLETED` printed |
| both flags                                  | **531** | +4                                                                   |

> The counts assume `git` is on `PATH`. Without `git`, `Git init policy`
> (six checks) and `CLI --no-git end-to-end` (three checks) are skipped,
> giving **518 / 520 / 520 / 522**.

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
│   ├── Validation.jl             # name/destination/profile/environment/scaffold validators
│   ├── ArgsParser.jl             # `new` argument parser (incl. --profile, --env, --scaffold)
│   ├── ProjectSpec.jl            # ProjectSpec, load_spec, profile ↔ environments resolution
│   ├── ProjectTemplates.jl       # file templates, incl. app/ and scaffold READMEs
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
julia release.jl 0.9.1 "load_spec and feedback from ThermoCalc" --test
```

The script:

- rejects duplicate flags (`--test --test`, `--allow-dirty --allow-dirty`)
  with `ArgumentError`-style usage errors;
- requires that the working tree is clean (`--allow-dirty` bypasses this
  with a warning listing the dirty files);
- requires that the new version is strictly greater than the current one;
- requires that the tag `vX.Y.Z` does not already exist;
- requires exactly one `const VERSION = v"..."` declaration in
  `src/JuliaProjectBootstrap.jl` before touching any file;
- verifies that all files in `src/` are present and that
  `src/JuliaProjectBootstrap.jl` includes `DependencyVerify.jl`;
- updates `Project.toml` (root and CLI), `const VERSION`, and runs
  `Pkg.resolve()` for all three environments;
- optionally runs the test suite (`--test`).

Git detection (since 0.4.2) distinguishes three states:

| State                         | Behaviour                                 |
| ----------------------------- | ----------------------------------------- |
| Inside a git worktree         | Full dirty-tree and tag-existence checks  |
| Git installed, not a worktree | Warning, checks skipped, release proceeds |
| Git not found in `PATH`       | Warning, checks skipped, release proceeds |

Only the recognized `not a git repository` message from `git rev-parse`
is classified as `:not_git`. Any other non-zero exit from `git rev-parse`
raises an exception with the captured `stderr`, as does any `git status`
failure inside a worktree.

The bump is **transactional**: a snapshot of the affected files is taken
before any write. If backup creation itself fails part-way, the original
files are untouched and no rollback is attempted. If `Pkg.resolve()` or
the optional test run fails **after** a complete backup, all files are
restored to the pre-bump state. If the restore itself fails, both errors
are reported and the backup directory is preserved for manual recovery.

The script does **not** create git commits or tags — those remain manual.

## Release notes

| Version   | Highlights                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| --------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **1.0.0** | First stable release. Public API and CLI behavior are now formally validated. `create_project` and `verify_project` reject invalid `ProjectSpec` instances (e.g., mutated `environments`, invalid names). Added cross-platform CI matrix (Linux, Windows, macOS × Julia 1.13 and latest). New test suite of 527 tests.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| **0.9.1** | `load_spec(path)` — build a `ProjectSpec` for an existing project on disk, so `verify_project` can be called from outside the generator. Closes the API gap where the keyword `ProjectSpec` constructor rejects existing destinations, leaving no public way to verify a real project. New `validate_existing_destination(path)` (minimal check: directory exists and contains `Project.toml`) used by `load_spec`. `load_spec` reads `name`/`uuid`/`version`/`environments`/`scaffold` from the project on disk; unknown `[workspace].projects` entries are dropped and later flagged by `verify_project`. README: `load_spec` in Library API, new "Verifying an existing project" subsection, troubleshooting entry for `--project=<generator>`, note that AutoGit does not create an initial commit, clarified keyword-API wording for 0.9.0. Feedback from a real ThermoCalc project (cp_polynomial scenario) drove these changes. Test suite extended from 457 to 477. Projects with an empty `[workspace].projects` or missing `:test` are also rejected by `verify_project` (ArgumentError from `validate_environments`) since v1.0.0. |
| **0.9.0** | Scientific project scaffold: new `scaffold::Symbol` field in `ProjectSpec` (`:none` default, `:scientific`); new CLI `--scaffold <NAME>` flag. The `:scientific` scaffold adds `experiments/`, `data/`, and `results/` — plain project directories that are **not** Pkg environments and never appear in `[workspace].projects`. `verify_project` checks scaffold files and rejects stray scaffold directories, separately from the environment set. `scaffold` is orthogonal to `profile` and `environments` — any combination is valid. Test suite extended from 380 to 457.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| **0.8.0** | `PROFILES` is now a read-only `ProfileRegistry`: `getindex` returns a fresh `Set{Symbol}`, iteration yields `Pair{Symbol,Set{Symbol}}`, `setindex!` / `delete!` raise `MethodError`. `RESERVED_NAMES` is now an immutable tuple. `ProjectSpec.environments` remains a mutable `Set{Symbol}` (documented as read-only; full immutability is deferred to a later breaking release) — mutating it does not leak into `PROFILES` or caller-provided sets, pinned by regression tests. Test suite extended from 362 to 380.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| **0.7.1** | `verify_project` hardening: `[workspace].projects` is now checked for **exact membership** (no unknown extra entries) and **canonical order** (`test, docs, benchmarks, app`, filtered by `spec.environments`). All previously added checks — duplicates, absolute paths, `..` components, per-environment presence/absence — are kept as pre-checks with their own error messages. A set-equal-but-misordered workspace yields an `order mismatch` error; any other deviation yields a general `mismatch` error. Test suite extended from 356 to 362.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| **0.7.0** | Project profiles: `:full` (default, identical to 0.6.0), `:package` (test only), `:scientific` (test+docs+benchmarks), `:cli` (test+app). CLI flags `--profile` and repeatable `--env`; `--no-app` becomes a subtractor over the resolved set. `ProjectSpec` gains `profile::Symbol` and `environments::Set{Symbol}`; `initialize_app` is removed (**breaking:** the 6-argument positional constructor `ProjectSpec(name, dest, version, uuid, init_git, init_app)` now raises `MethodError`). `create_project` and `verify_project` are gated per environment: `test/`, `docs/`, `benchmarks/`, `app/` are present iff their environment is in `spec.environments`, and absent otherwise. `verify_project` hardening: explicit `haskey`+type checks for root `Project.toml` (`name`/`uuid`/`version`) so corrupted files yield "missing required key" instead of `KeyError`; `[workspace].projects` validated for duplicates, absolute paths, and `..` components. Test suite extended from 206 to 356.                                                                                                                                      |
| **0.6.0** | Application support: separate `app/` subproject (`app/Project.toml` with `name`/`uuid`/`version`, `[deps]`/`[sources]`/`[apps]`, and `app/src/<Name>CLI.jl` with `@main`). `ProjectSpec` gains `initialize_app::Bool = true`. CLI `--no-app` opts out. `bin/<name>` delegates to `<Name>CLI.main` when `app/` is present. `verify_project` structurally validates `app/Project.toml` and checks that the CLI source file exists; the `@main` entry point is exercised by the end-to-end test. `.gitignore` now covers `app/Manifest.toml`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| **0.5.0** | AutoGit — safe `git init` in generated projects with worktree detection (`is_inside_git_worktree`) and `--no-git` opt-out; `ProjectSpec` gains `initialize_git::Bool = true`; `parse_new_args` accepts `--no-git`; `preview_project` reports the actual git outcome in `--dry-run`; GitHub Actions CI in generated projects.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| **0.4.3** | `verify_project` validates nested `[deps]` and `[sources]` in each sub-environment via two helpers in `src/DependencyVerify.jl`. Corrupted TOML now produces a clear `ErrorException` instead of `KeyError` / `MethodError`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| **0.4.2** | `release.jl` skips rollback when backup creation fails; preserves backup on rollback failure; `git rev-parse` failures are classified; `bump_source` requires exactly one `const VERSION`; duplicate CLI flags rejected; `ArgsParser` rejects duplicates; `verify_project` validates `[workspace]` structure.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| **0.4.1** | Release workflow hardening; `verify_project` enforces root-dep isolation; exact-exception tests; consolidated sub-environment tests; MIT license; troubleshooting guide.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **0.4.0** | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl) as a Workspace member.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| **0.3.0** | Documentation environment (`docs/`, Documenter.jl) as a Workspace member.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| **0.2.0** | CLI options `--path`, `--version`, `--dry-run`; strict `verify_project`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| **0.1.0** | Package + Workspace + Tests + CLI.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |

## Troubleshooting

### `Package <Name> not found` when running the generated CLI

The generated `bin/<name>` activates the `app/` subproject, and `using
<Name>` inside the CLI is resolved through `[sources].path = ".."`. That
requires the root `Manifest.toml`. If you see:

```
ERROR: Package <Name> not found in current path.
```

run `Pkg.instantiate()` once at the project root:

```bash
cd <Name>
julia --project=. -e 'using Pkg; Pkg.instantiate()'
./bin/<name>
```

This applies equally to `julia --project=app -m <Name>CLI`.

### `JuliaProjectBootstrap` not found when calling `load_spec` / `verify_project`

`load_spec` and `verify_project` belong to the `JuliaProjectBootstrap`
package. A generated project's `Project.toml` does **not** depend on
`JuliaProjectBootstrap` — so `julia --project=.` inside the generated
project cannot see them. This is expected Julia behavior, not a bug.

To call `load_spec` / `verify_project` on an existing project, activate
the **generator's** project, not the project being verified. The current
working directory can stay inside the project; only the active project
changes:

```bash
cd /path/to/existing/project
julia --project=/path/to/JuliaProjectBootstrap -e '
    using JuliaProjectBootstrap
    spec = load_spec(pwd())
    verify_project(spec)
    println("OK")
'
```

The same applies to any script that calls `using JuliaProjectBootstrap`
from outside the generator's own development environment. If you want to
call these functions frequently, either install the generator as a Julia
App (see [Installation](#installation)) or use a wrapper script with the
correct `--project` flag.

### AutoGit created no `.git/` in the generated project

Three cases are silent, by design:

- `--no-git` was passed (or `ProjectSpec(initialize_git=false)`).
- `git` is not on `PATH`. AutoGit emits `@warn` and skips; the rest of
  the project is unaffected.
- `parent` is already inside an existing git worktree (e.g. generating
  `ThermoCalc/` inside a monorepo). AutoGit emits `@info` and skips, so
  no nested `.git/` is created.

If `.git/` exists but `git log` is empty: this is intentional. AutoGit
initializes the repository but does **not** create an initial commit —
the first commit message and any pre-commit hooks are yours to control.
Run `git add -A && git commit -m "initial"` yourself when ready.

### No `app/` directory was created

Common cases:

- `--no-app` was passed. The project contains the library and its
  `bin/<name>` launcher; it does **not** contain a separate CLI
  application package. `[workspace].projects` does not list `"app"`.
- A profile without `:app` was used (`--profile package`,
  `--profile scientific`, or `--env test --env docs`). Same outcome —
  the resolved environment set contains no `:app`.
- `[workspace].projects` was edited to remove `"app"` after generation.
  Re-run `create_project` in a fresh directory or adjust the spec's
  `environments`.

### `Unexpected <dir>/ directory (<env> not in environments)` when running `verify_project`

`verify_project` is strict about the environment set: if
`spec.environments` does not contain `:docs`, `:benchmarks`, or `:app`,
the corresponding directory must **not** exist. This catches accidental
copies or manual additions from a different profile. Two ways to fix:

- **Correct the spec**: pass the environment set that matches the
  actual file tree, e.g. `ProjectSpec("X"; parent=p, environments=Set([:test, :docs]))`.
- **Delete the extra directory**: `rm -rf docs/` (or whatever the
  message names) if the environment genuinely should not be present.

The inverse error, `Missing expected file: docs/Project.toml`, means
`spec.environments` claims `:docs` but the directory was removed.
Restore the file (or adjust the spec).

### `Unexpected <dir>/ directory (scaffold is none)` when running `verify_project`

Since 0.9.0, `verify_project` also checks scaffold directories. With
`scaffold=:none` (the default), `experiments/`, `data/`, and `results/`
must **not** exist. If they should be present, regenerate with
`--scaffold scientific` (or pass `scaffold=:scientific` in
`ProjectSpec`). If they were added by hand, either delete them or
regenerate the project.

The inverse error, `Missing expected file: experiments/README.md` (or
`data/README.md`, `results/README.md`, `results/.gitignore`), means
`scaffold=:scientific` is set but a required file was removed. Restore
it or remove the whole directory.

### `[workspace].projects order mismatch` or `mismatch` when running `verify_project`

Since 0.7.1, `verify_project` also enforces **exact membership** and
**canonical order** of `[workspace].projects`:

- The set of entries must equal the environment set of `spec`,
  projected through the canonical order `test, docs, benchmarks, app`.
  An unknown extra entry fails.
- The order must match the canonical order for that set. A set-equal
  but reordered list fails with:

  ```
  [workspace].projects order mismatch: expected ["test", "docs", ...], got [...]
  ```

  Any other deviation (unknown entry, missing entry, wrong type after
  the TOML round-trip) fails with a general `mismatch` error.

To fix, either regenerate the project or restore the canonical list.
For example, a `:full` project must have exactly
`["test", "docs", "benchmarks", "app"]`; a `:scientific` project must
have exactly `["test", "docs", "benchmarks"]`. Scaffold directories
(`experiments/`, `data/`, `results/`) are **not** Pkg environments and
must not be listed.

### `PROFILES` cannot be mutated

Since 0.8.0 `PROFILES` is a read-only `ProfileRegistry`:

- `PROFILES[:name]` returns a fresh `Set{Symbol}` on every access —
  mutating it is a no-op for the registry.
- `PROFILES[:name] = ...` raises `MethodError`.
- `delete!(PROFILES, :name)` raises `MethodError`.

If you need a custom environment set, use
`ProjectSpec("X"; parent=p, environments=Set([...]))` or CLI
`--env test --env docs` — do **not** try to mutate `PROFILES`.

### Scientific scaffold cannot be recovered after removing all directories

`load_spec` infers `scaffold=:scientific` from the presence of
`experiments/`, `data/`, or `results/`. If **all three** are removed,
`load_spec` returns `scaffold=:none`, and `verify_project` cannot detect
the loss. This is a known limitation; persisting scaffold metadata in
`Project.toml` is deferred to a future release.

### `verify_project` fails after manual edits

`verify_project` raises `ErrorException` for invariant violations.
TOML parse errors and filesystem errors are propagated unchanged from
`TOML.parsefile`, `isfile`, and `filemode` — they are not wrapped.
`verify_project` is strict by design. It performs **structural**
checks — file presence, UUID matches, `[workspace]` membership, order,
and structure, `[sources]` paths, the CLI executable bit, root-dep
isolation, nested `[deps]`/`[sources]` in each present sub-environment,
scaffold files (when `scaffold=:scientific`), and the structure of
`app/Project.toml` when `:app` is in the set:

- `name` equal to `<Name>CLI`,
- deterministic `uuid5(root_uuid, "<Name>CLI")`,
- `version` equal to the root package version,
- `[deps]` and `[sources]` for the parent package,
- `[apps]` containing the lowercased command name, and the value for
  that key is a table.

Since 0.7.0 it also validates:

- **Root `Project.toml`** — `name`, `uuid`, `version` must exist and be
  strings; a corrupted file yields `Project.toml: missing required key
"uuid"` instead of `KeyError`.
- **`[workspace].projects`** — no duplicates, no absolute paths, no
  `..` components.

Since 0.7.1 the same section is also compared against the expected
list for `spec.environments` — see the previous troubleshooting entry
for the exact error wording.

Since 0.9.0 scaffold directories are checked separately: with
`scaffold=:scientific`, the four files under `experiments/`, `data/`,
and `results/` must exist; with `scaffold=:none`, those directories
must not exist.

It checks that `app/src/<Name>CLI.jl` exists when `:app` is present.
The contents of the CLI source are not parsed or validated by
`verify_project`; the functional `@main` entry point is exercised
end-to-end by the `App: run end-to-end` test.

If you edited a generated project and broke one of these invariants,
the error message names the exact file and condition. `verify_project`
deliberately does **not** check for the presence of `.git/`.

If you want to call `verify_project` from outside the generator, use
`load_spec(path)` to build the spec from the project on disk — see
[Verifying an existing project](#verifying-an-existing-project).

### Rollback of a failed `release.jl --test`

`release.jl` snapshots the affected files before writing. Two rollback
cases are distinguished:

- **Backup incomplete**: the original files were never modified;
  `restore!()` is **not** called.
- **Backup complete, then failure**: `restore!()` runs. If the restore
  itself fails, both errors are reported and the backup directory is
  preserved for manual recovery.

### Slow first `Pkg.test()`

The first run downloads `Documenter.jl`, `BenchmarkTools.jl`, and their
artefacts. Subsequent runs take ~60–90 s for the default suite (the
`Integration: profile matrix`, `Integration: profile *` tests, the
`CLI: --scaffold` subprocess invocations, and the
`App: run end-to-end` / `App: bin fallback` tests each spawn a Julia
subprocess and/or run `Pkg.instantiate()`).

## Roadmap

| Version      | Features                                                                                                                                      |
| ------------ | --------------------------------------------------------------------------------------------------------------------------------------------- |
| **0.1.0** ✅ | Package + Workspace + Tests + CLI                                                                                                             |
| **0.2.0** ✅ | CLI options: `--path`, `--version`, `--dry-run`; strict `verify_project`                                                                      |
| **0.3.0** ✅ | Documentation environment (`docs/`, Documenter.jl)                                                                                            |
| **0.4.0** ✅ | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl)                                                                                     |
| **0.4.1** ✅ | Release workflow hardening; license; troubleshooting                                                                                          |
| **0.4.2** ✅ | Release workflow fixes; duplicate-option rejection; strict `[workspace]` validation                                                           |
| **0.4.3** ✅ | `verify_project` hardening: nested `[deps]` / `[sources]` structure validation                                                                |
| **0.5.0** ✅ | AutoGit (safe `git init` with worktree detection; `--no-git` opt-out); GitHub Actions CI in generated projects                                |
| **0.6.0** ✅ | Application support: `app/` subproject, Julia Apps (`[apps]`, `@main`), `--no-app`                                                            |
| **0.7.0** ✅ | Project profiles (`full`/`package`/`scientific`/`cli`), `--profile` / `--env`, per-environment generation and verification                    |
| **0.7.1** ✅ | `verify_project`: exact `[workspace].projects` membership + canonical order                                                                   |
| **0.8.0** ✅ | `PROFILES` as read-only `ProfileRegistry`; `RESERVED_NAMES` as immutable tuple; aliasing regression tests                                     |
| **0.9.0** ✅ | Scientific project scaffold (`scaffold=:scientific`, `--scaffold`); `experiments/` / `data/` / `results/` as plain project directories        |
| **0.9.1** ✅ | `load_spec(path)` for verifying existing projects; README fixes from ThermoCalc feedback                                                      |
| **1.0.0** ✅ | Stable public API and CLI behavior; reliable project generation and structural verification; validated Julia compatibility; cross-platform CI |

## License

MIT — see [LICENSE](LICENSE).
