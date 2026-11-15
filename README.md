# JuliaProjectBootstrap.jl

**Modern Julia project generator** for Julia 1.13+.

`JuliaProjectBootstrap.jl` creates Julia packages that follow the modern
project model: a package at the root, a `Workspace` with a separate test
environment, and a working CLI. It does not reimplement Pkg — it
orchestrates the official `Pkg` API to produce a valid, reproducible
project layout.

## Requirements

- Julia 1.13 or newer
- Git (optional, for versioning generated projects)

No third-party dependencies. Only Julia standard libraries are used
(`Pkg`, `TOML`, `UUIDs`).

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
└── bin/
    └── thermocalc
```

Instantiate dependencies (creates the root `Manifest.toml` for the whole
workspace):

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

## What the generator produces

The generated project follows the modern Julia 1.13+ model:

- **Root `Project.toml`** declares name, UUID (generated automatically),
  version, `[compat] julia = "1.13"`, and a `[workspace]` section listing
  `test`.
- **`test/Project.toml`** registers the parent package through `[sources]`
  (`ThermoCalc = {path = ".."}`) and `Test` as dependencies.
- **Legacy sections `[extras]` and `[targets]` are never generated.**
- **A single root `Manifest.toml`** is resolved by `Pkg.instantiate()` for
  the entire workspace. No per-child `Manifest.toml` is created.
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

The test suite (60 tests) includes:

- Unit tests for name and destination validation.
- `ProjectSpec` construction tests.
- CLI argument parsing tests (defaults, `--path`, `--version`, `--dry-run`,
  error cases).
- An integration test that creates a temporary project, loads it in a
  separate Julia process, executes the generated CLI, and verifies the
  workspace configuration.
- A `TEST_UUID` resolution test that runs `Pkg.instantiate()` on a
  generated project to confirm the standard-library UUID is valid.

### Repository layout

```
JuliaProjectBootstrap/
├── Project.toml                  # library manifest
├── Manifest.toml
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

## Roadmap

| Version      | Features                                                                 |
| ------------ | ------------------------------------------------------------------------ |
| **0.1.0** ✅ | Package + Workspace + Tests + CLI                                        |
| **0.2.0** ✅ | CLI options: `--path`, `--version`, `--dry-run`; strict `verify_project` |
| 0.3.0        | Documentation environment (`docs/`, Documenter.jl)                       |
| 0.4.0        | Benchmarks environment (`benchmarks/`, BenchmarkTools.jl)                |
| 0.5.0        | Julia Apps in generated projects; Git init; GitHub Actions               |
| 0.6.0        | Project profiles (`--type package`, `--type cli`, `--type scientific`)   |
| 1.0.0        | Full scientific and engineering project generator                        |

## License

Not yet specified. A `LICENSE` file should be added before publishing
this repository.
