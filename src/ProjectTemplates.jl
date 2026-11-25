const TEST_UUID = "8dfed614-e22c-5e08-85e1-65c5234f0b40"  # Test
const DOCUMENTER_UUID = "e30172f5-a6a5-5a46-863b-614d45cd2de4"  # Documenter
const BENCHMARKTOOLS_UUID = "6e4b80f9-dd63-53aa-95a3-0cdb28fa8baf"  # BenchmarkTools

# ---------- Root Project.toml ----------
# `[workspace].projects` is derived from `spec.environments` in the
# canonical order (`VALID_ENVIRONMENTS`), so a `:full` project still
# emits `["test", "docs", "benchmarks", "app"]` exactly as in 0.6.0.
function project_toml(spec::ProjectSpec)
    workspace_projects = [
        String(e) for e in VALID_ENVIRONMENTS if e in spec.environments
    ]
    data = Dict{String,Any}(
        "name" => spec.name,
        "uuid" => string(spec.uuid),
        "version" => string(spec.version),
        "compat" => Dict("julia" => "1.13"),
        "workspace" => Dict("projects" => workspace_projects)
    )
    io = IOBuffer()
    TOML.print(io, data)
    return String(take!(io))
end

# ---------- test/ ----------
function test_project_toml(spec::ProjectSpec)
    data = Dict{String,Any}(
        "deps" => Dict(spec.name => string(spec.uuid), "Test" => TEST_UUID),
        "sources" => Dict(spec.name => Dict("path" => ".."))
    )
    io = IOBuffer()
    TOML.print(io, data)
    return String(take!(io))
end

function test_template(spec::ProjectSpec)
    return """
    using Test
    using $(spec.name)

    @testset "$(spec.name) tests" begin
        @test $(spec.name).greet() === nothing
        @test $(spec.name).square(3) == 9
    end
    """
end

# ---------- bin/ ----------
# With `:app in spec.environments` (default in `:full` and `:cli`
# profiles) the script activates the `app/` subproject and delegates to
# the `@main` entry point defined in `app/src/<Name>CLI.jl`. Without
# `:app` the script activates the root project and uses the library
# directly (0.5.0 behavior).
function bin_template(spec::ProjectSpec)
    cli = lowercase(spec.name)
    if :app in spec.environments
        return """
        #!/usr/bin/env julia
        using Pkg
        Pkg.activate(joinpath(@__DIR__, "..", "app"))
        using $(spec.name)CLI
        exit($(spec.name)CLI.main(ARGS))
        """
    else
        return """
        #!/usr/bin/env julia
        using Pkg
        Pkg.activate(joinpath(@__DIR__, ".."))
        using $(spec.name)

        println("$(spec.name) started!")
        $(spec.name).greet()
        """
    end
end

# ---------- app/ ----------
function app_project_toml(spec::ProjectSpec)
    cli_name = "$(spec.name)CLI"
    # Deterministic UUID derived from the main package UUID and CLI name.
    # Same `spec` → same CLI UUID (pure function); different packages →
    # different CLI UUIDs. `name` is required so that `julia -m <Name>CLI`
    # and `Pkg.Apps.develop` can load `app/` as a package (not just as
    # an environment).
    cli_uuid = uuid5(spec.uuid, cli_name)
    data = Dict{String,Any}(
        "name" => cli_name,
        "uuid" => string(cli_uuid),
        "version" => string(spec.version),
        "deps" => Dict(spec.name => string(spec.uuid)),
        "sources" => Dict(spec.name => Dict("path" => "..")),
        "apps" => Dict(lowercase(spec.name) => Dict{String,Any}())
    )
    io = IOBuffer()
    TOML.print(io, data)
    return String(take!(io))
end

function app_source_template(spec::ProjectSpec)
    return """
    module $(spec.name)CLI

    using $(spec.name)

    function (@main)(args)
        println("$(spec.name) started!")
        $(spec.name).greet()
        return 0
    end

    end # module
    """
end

# ---------- README ----------
# Section order is fixed: CLI/Usage → Tests → Benchmarks → Documentation
# → Experiments → Data → Results. Sections whose environment is absent
# from `spec.environments` (or whose scaffold is not active) are omitted
# entirely (not replaced by a placeholder), so `:package` yields a README
# without Benchmarks/Documentation headers and `scaffold=:none` yields a
# README without Experiments/Data/Results headers.
function readme_template(spec::ProjectSpec)
    cli = lowercase(spec.name)
    envs = spec.environments

    cli_section = if :app in envs
        """
        ## CLI

        Both invocations activate the `app/` subproject and resolve
        `$(spec.name)` through `[sources]`. Instantiate the workspace once
        at the project root before the first run:

            julia --project=. -e 'using Pkg; Pkg.instantiate()'

        Then:

            ./bin/$(cli)

        Or, using the native Julia Apps mechanism (experimental in Julia 1.13):

            julia --project=app -m $(spec.name)CLI
        """
    else
        """
        ## Usage

            ./bin/$(cli)
        """
    end

    parts = String[strip(cli_section)]

    if :test in envs
        push!(parts, strip("""
        ## Tests

            julia --project=. -e 'using Pkg; Pkg.test()'
        """))
    end

    if :benchmarks in envs
        push!(parts, strip("""
        ## Benchmarks

            julia --project=. -e 'using Pkg; Pkg.activate("benchmarks"); include("benchmarks/runbenchmarks.jl")'
        """))
    end

    if :docs in envs
        push!(parts, strip("""
        ## Documentation

            julia --project=. -e 'using Pkg; Pkg.activate("docs"); include("docs/make.jl")'
        """))
    end

    if spec.scaffold === :scientific
        push!(parts, strip("""
        ## Experiments

        Research scripts live in `experiments/`. See
        `experiments/README.md` for naming and execution rules.

        ## Data

        Input data lives in `data/`. See `data/README.md` for storage and
        provenance rules.

        ## Results

        Computed results live in `results/`. See `results/README.md` for
        output conventions. Generated results are ignored by Git by
        default (see `results/.gitignore`).
        """))
    end

    body = join(parts, "\n\n")
    return """
    # $(spec.name)

    Generated by JuliaProjectBootstrap.jl.

    $(body)
    """
end

# ---------- .gitignore ----------
function gitignore_template()
    return """
    docs/build/
    docs/Manifest.toml
    benchmarks/Manifest.toml
    test/Manifest.toml
    app/Manifest.toml
    *.jl.cov
    *.jl.*.cov
    *.jl.mem
    .vscode/
    .idea/
    """
end

# ---------- docs/ ----------
function docs_project_toml(spec::ProjectSpec)
    data = Dict{String,Any}(
        "deps" => Dict(
            "Documenter" => DOCUMENTER_UUID,
            spec.name => string(spec.uuid)
        ),
        "sources" => Dict(
            spec.name => Dict("path" => "..")
        )
    )
    io = IOBuffer()
    TOML.print(io, data)
    return String(take!(io))
end

function docs_make_template(spec::ProjectSpec)
    return """
    using Documenter
    using $(spec.name)

    makedocs(
        sitename = "$(spec.name).jl",
        modules  = [$(spec.name)],
        pages    = [
            "Home" => "index.md",
            "API"  => "api.md",
        ],
        remotes  = nothing,
        doctest  = true,
        format = Documenter.HTML(
            edit_link = nothing,
            repolink  = nothing,
        ),
    )
    """
end

function docs_index_template(spec::ProjectSpec)
    return """
    # $(spec.name).jl

    Documentation for $(spec.name).

    ## Getting started

    ```julia
    using $(spec.name)
    $(spec.name).greet()
    $(spec.name).square(3)  # 9
    ```
    """
end

function docs_api_template(spec::ProjectSpec)
    return """
    # API Reference

    ```@docs
    $(spec.name).greet
    $(spec.name).square
    ```
    """
end

# ---------- benchmarks/ ----------
function benchmarks_project_toml(spec::ProjectSpec)
    data = Dict{String,Any}(
        "deps" => Dict(
            "BenchmarkTools" => BENCHMARKTOOLS_UUID,
            spec.name => string(spec.uuid)
        ),
        "sources" => Dict(
            spec.name => Dict("path" => "..")
        )
    )
    io = IOBuffer()
    TOML.print(io, data)
    return String(take!(io))
end

function benchmarks_run_template(spec::ProjectSpec)
    return """
    using BenchmarkTools
    using $(spec.name)

    x = 2

    println("Benchmarking $(spec.name).square ...")
    trial = @benchmark $(spec.name).square(\$x)
    display(trial)
    println("BENCHMARK_COMPLETED")
    """
end

# ---------- scaffold: experiments/, data/, results/ (0.9.0) ----------
# Scaffold directories are ordinary project directories — they are NOT
# Pkg environments, have no `Project.toml`, and do NOT appear in
# `[workspace].projects`. Generated only when `spec.scaffold === :scientific`.
#
# Templates intentionally have no external dependencies and no artificial
# example scripts. Their job is to establish conventions for a research
# project, not to demonstrate a specific workflow.

function experiments_readme_template()
    return """
    # Experiments

    Research and computational experiments live in this directory.

    ## Naming

    Use a zero-padded numeric prefix and a short descriptive name:

    ```
    001_initial_test.jl
    002_parameter_study.jl
    003_sensitivity_analysis.jl
    ```

    The numeric prefix fixes execution order and makes experiments easy
    to reference from notes and results.

    ## Execution

    Each experiment is a standalone Julia script. Run it from the
    project root, for example:

    ```
    julia --project=. experiments/001_initial_test.jl
    ```

    An experiment script should:

    - read its inputs from `data/`;
    - write its outputs to `results/`;
    - be self-contained (no hidden state between experiments);
    - record the parameters it uses (either inline or in a companion
      file under `results/`).

    ## Reproducibility

    Record the package version and the Julia version with each result.
    A `Project.toml` `[compat]` section pins the Julia version; the root
    `Manifest.toml` pins the exact dependency versions.
    """
end

function data_readme_template()
    return """
    # Data

    Input data for experiments lives in this directory.

    ## What belongs here

    - measurements and observations;
    - prepared datasets;
    - configuration files that describe inputs.

    ## What does NOT belong here

    - computed results — put those in `results/`;
    - experiment scripts — put those in `experiments/`.

    ## Versioning

    Small and openly licensed datasets **should** be committed to Git so
    that the repository stays reproducible.

    For large datasets, use one of:

    - [Git LFS](https://git-lfs.github.com/);
    - a stable external source referenced from a small metadata file in
      this directory (URL, checksum, retrieval date);
    - a data download script, if the dataset can be fetched reliably.

    Do not add a blanket `.gitignore` here — the choice of what to
    version depends on the specific dataset, and the default should be
    "commit small inputs, reference large ones".
    """
end

function results_readme_template()
    return """
    # Results

    Computed outputs live in this directory: tables, plots, numerical
    results, reports, and intermediate artefacts.

    ## Organisation

    Group results by experiment. Recommended layout:

    ```
    results/
    001_initial_test/
        summary.csv
        plot.png
    002_parameter_study/
        summary.csv
    ```

    The numeric prefix should match the corresponding experiment in
    `experiments/`.

    ## Versioning

    Generated results are ignored by Git by default (see
    `results/.gitignore`). Commit a result only if it is small, stable,
    and serves as a reference value — for example, a baseline output
    used by tests.

    This directory itself and `README.md` are always tracked, so the
    layout is preserved across clones.
    """
end

function results_gitignore_template()
    return """
    # Ignore generated results by default. Keep the directory structure
    # and its documentation under version control.
    *
    !.gitignore
    !README.md
    """
end

# ---------- .github/workflows/ci.yml ----------
function ci_workflow_template(spec::ProjectSpec)
    return """
    name: CI

    on:
      push:
        branches: [main, master]
      pull_request:

    jobs:
      test:
        runs-on: ubuntu-latest
        strategy:
          fail-fast: false
          matrix:
            julia-version: ['1.13', '1']
        steps:
          - uses: actions/checkout@v4
          - uses: julia-actions/setup-julia@v2
            with:
              version: \${{ matrix.julia-version }}
          - uses: julia-actions/cache@v1
          - uses: julia-actions/julia-buildpkg@v1
          - uses: julia-actions/julia-runtest@v1
    """
end

# ---------- src/ ----------
function source_template(spec::ProjectSpec)
    return """
    module $(spec.name)

    \"\"\"
        greet()

    Print a greeting for $(spec.name).
    \"\"\"
    greet() = println("Hello from $(spec.name)!")

    \"\"\"
        square(x)

    Return `x * x`. Used by the generated benchmark example.
    \"\"\"
    square(x) = x * x

    end # module
    """
end
