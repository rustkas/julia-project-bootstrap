# JuliaProjectBootstrap.jl

**Modern Julia project generator** for Julia 1.13+.

`JuliaProjectBootstrap.jl` creates Julia packages that follow the modern
project model: a package at the root, a `Workspace` with separate test
and documentation environments, and a working CLI. It does not reimplement
Pkg — it orchestrates the official `Pkg` API to produce a valid,
reproducible project layout.

## Requirements

- Julia 1.13 or newer
- Git (optional, for versioning generated projects)

The generator itself has **no third-party dependencies** — only Julia
standard libraries (`Pkg`, `TOML`, `UUIDs`). Generated projects declare
their own dependencies per environment: `Test` for `test/` and
`Documenter.jl` for `docs/`. Nothing else is required from the user.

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
└── bin/
    └── thermocalc
```

Instantiate dependencies (creates the root `Manifest.toml` for the whole
workspace, including `test` and `docs`):

```bash
cd ThermoCalc
julia --project=. -e 'using Pkg; Pkg.instantiate()'
```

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

## What the generator produces

The generated project follows the modern Julia 1.13+ model:

- **Root `Project.toml`** declares name, UUID (generated automatically),
  version, `[compat] julia = "1.13"`, and a `[workspace]` section listing
  `test` and `docs`.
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

- **Legacy sections `[extras]` and `[targets]` are never generated.**
- **A single root `Manifest.toml`** is resolved by `Pkg.instantiate()` for
  the entire workspace. No per-child `Manifest.toml` is created.
- **`.gitignore`** covers `docs/build/`, `docs/Manifest.toml`,
  `test/Manifest.toml`, and common coverage artefacts.
- **`bin/<name>`** is an ordinary Julia script that activates the local
  project. The native Julia Apps mechanism (`[apps]` and `Pkg.Apps`) is
  used by the generator's own CLI, but is not yet emitted into generated
  projects (planned for 0.5.0).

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

| Symbol                                     | Purpose                                         |
| ------------------------------------------ | ----------------------------------------------- |
| `ProjectSpec(name; parent, version, uuid)` | Describe a project to create                    |
| `validate_name(name)`                      | Return `true` or throw `ArgumentError`          |
| `validate_destination(path)`               | Check that the destination can be created       |
| `create_project(spec)`                     | Write the project to disk and return its path   |
| `verify_project(spec)`                     | Check an existing project for consistency       |
| `parse_new_args(args)`                     | Parse `new` command arguments into a NamedTuple |
| `version()`                                | Return the library version                      |

## Development

Clone the repository and run the test suite:

```bash
git clone <repo-url> JuliaProjectBootstrap
cd JuliaProjectBootstrap
julia --project=. -e 'using Pkg; Pkg.test()'
```

The default test suite (80 tests) covers:

- Name and destination validation.
- `ProjectSpec` construction.
- CLI argument parsing — including rejection of flag-like values for
  `--path` and `--version`.
- `CLI --version disambiguation`: the global `--version` prints the
  library version, while `new ... --version X` sets the generated
  package version.
- Integration: create a temporary project, load it in a separate Julia
  process, execute the generated CLI, verify the workspace configuration
  and the docs sub-environment.
- `TEST_UUID` resolution: runs `Pkg.instantiate()` on a generated project
  to confirm the standard-library UUID is valid.

An opt-in test builds the documentation end-to-end — it runs `makedocs`
and checks that `docs/build/index.html` exists, adding four integration
assertions (84 tests in total):

```bash
JULIA_PROJECT_BOOTSTRAP_FULL_DOCS=1 julia --project=. -e 'using Pkg; Pkg.test()'
```

### Repository layout

```
JuliaProjectBootstrap/
├── Project.toml                  # package metadata and dependencies
├── Manifest.toml                 # resolved dependency versions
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
julia release.jl 0.4.0 "Benchmarks Environment" --test
```

The script:

- requires that the working tree is clean (`--allow-dirty` bypasses this);
- requires that the new version is strictly greater than the current one;
- requires that the tag `vX.Y.Z` does not already exist — the script
  aborts otherwise;
- updates `Project.toml` (root and CLI), `const VERSION` in
  `src/JuliaProjectBootstrap.jl`, and runs `Pkg.resolve()` for all three
  environments;
- optionally runs the test suite (`--test`).

The bump is **transactional**: a snapshot of the affected files (including
`Manifest.toml`) is taken before any write; if `Pkg.resolve()` or the
optional test run fails, all files are restored to the pre-bump state.

The script does **not** create git commits or tags — those remain manual.

## Roadmap

| Version      | Features                                                                 |
| ------------ | ------------------------------------------------------------------------ |
| **0.1.0** ✅ | Package + Workspace + Tests + CLI                                        |
| **0.2.0** ✅ | CLI options: `--path`, `--version`, `--dry-run`; strict `verify_project` |
| **0.3.0** ✅ | Documentation environment (`docs/`, Documenter.jl)                       |
| 0.4.0        | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl)                |
| 0.5.0        | Julia Apps in generated projects; Git init; GitHub Actions               |
| 0.6.0        | Project profiles (`--type package`, `--type cli`, `--type scientific`)   |
| 1.0.0        | Full scientific and engineering project generator                        |

## License

Not yet specified. A `LICENSE` file should be added before publishing
this repository.
