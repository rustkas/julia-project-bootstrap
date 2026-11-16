using Test
using TOML
using JuliaProjectBootstrap
using JuliaProjectBootstrap: parse_new_args

@testset "JuliaProjectBootstrap" begin

    @testset "Project name validation" begin
        @test validate_name("ThermoCalc")
        @test validate_name("MyProject")
        @test validate_name("Project_2026")

        @test_throws ArgumentError validate_name("")
        @test_throws ArgumentError validate_name("123Project")
        @test_throws ArgumentError validate_name("My-Project")
        @test_throws ArgumentError validate_name("My Project")
        @test_throws ArgumentError validate_name("module")
    end

    @testset "Destination validation" begin
        mktempdir() do parent
            dest = joinpath(parent, "ThermoCalc")
            @test validate_destination(dest)
            mkdir(dest)
            @test_throws ArgumentError validate_destination(dest)
        end
    end

    @testset "ProjectSpec" begin
        mktempdir() do parent
            spec = ProjectSpec("ThermoCalc"; parent=parent)
            @test spec.name == "ThermoCalc"
            @test spec.version == v"0.1.0"
            @test isabspath(spec.destination)
            @test !ispath(spec.destination)
            @test spec.initialize_git            # default is true (0.5.0)
            @test spec.initialize_app            # default is true (0.6.0)

            spec2 = ProjectSpec("X"; parent=parent, initialize_git=false)
            @test !spec2.initialize_git

            spec3 = ProjectSpec("Y"; parent=parent, initialize_app=false)
            @test !spec3.initialize_app
        end
    end

    @testset "CLI argument parsing" begin
        o = parse_new_args(["ThermoCalc"])
        @test o.name == "ThermoCalc"
        @test o.version == v"0.1.0"
        @test !o.dry_run
        @test !o.no_git
        @test !o.no_app

        o = parse_new_args(["ThermoCalc", "--version", "0.2.0"])
        @test o.version == v"0.2.0"

        o = parse_new_args(["ThermoCalc", "--path", "/tmp"])
        @test o.parent == "/tmp"

        o = parse_new_args(["ThermoCalc", "--dry-run"])
        @test o.dry_run

        o = parse_new_args(["ThermoCalc", "--no-git"])
        @test o.no_git
        @test !o.dry_run

        o = parse_new_args(["ThermoCalc", "--no-app"])
        @test o.no_app
        @test !o.dry_run

        # Combined flags
        o = parse_new_args(["ThermoCalc", "--dry-run", "--no-git"])
        @test o.dry_run
        @test o.no_git

        o = parse_new_args(["ThermoCalc", "--dry-run", "--no-app"])
        @test o.dry_run
        @test o.no_app

        o = parse_new_args(["ThermoCalc", "--no-git", "--no-app"])
        @test o.no_git
        @test o.no_app

        @test_throws ArgumentError parse_new_args(String[])
        @test_throws ArgumentError parse_new_args(["A", "B"])
        @test_throws ArgumentError parse_new_args(["A", "--version", "bad"])
        @test_throws ArgumentError parse_new_args(["A", "--unknown"])
        @test_throws ArgumentError parse_new_args(["A", "--path"])
        @test_throws ArgumentError parse_new_args(["A", "--path", "--dry-run"])
        @test_throws ArgumentError parse_new_args(["A", "--version"])
        @test_throws ArgumentError parse_new_args(["A", "--version", "--dry-run"])

        # Duplicate options are rejected (0.4.2 / 0.5.0 / 0.6.0)
        @test_throws ArgumentError parse_new_args(["A", "--path", "/a", "--path", "/b"])
        @test_throws ArgumentError parse_new_args(["A", "--version", "0.2.0", "--version", "0.3.0"])
        @test_throws ArgumentError parse_new_args(["A", "--dry-run", "--dry-run"])
        @test_throws ArgumentError parse_new_args(["A", "--no-git", "--no-git"])
        @test_throws ArgumentError parse_new_args(["A", "--no-app", "--no-app"])
    end

    @testset "CLI --version disambiguation" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        out = withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
            read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI --version`, String)
        end
        @test occursin(string(JuliaProjectBootstrap.version()), out)

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new VerProbe --path $parent --version 0.3.0`, String)
            end
            @test occursin("created successfully", out)

            project = TOML.parsefile(joinpath(parent, "VerProbe", "Project.toml"))
            @test project["version"] == "0.3.0"
        end
    end

    @testset "Integration: create and verify" begin
        mktempdir() do parent
            spec = ProjectSpec("ThermoCalc"; parent=parent)
            path = create_project(spec)

            @test isdir(path)
            @test isdir(joinpath(path, "src"))
            @test isdir(joinpath(path, "test"))
            @test isdir(joinpath(path, "bin"))
            @test isdir(joinpath(path, "docs"))
            @test isdir(joinpath(path, "benchmarks"))
            @test isdir(joinpath(path, ".github", "workflows"))
            @test isdir(joinpath(path, "app", "src"))

            @test isfile(joinpath(path, "Project.toml"))
            @test isfile(joinpath(path, "README.md"))
            @test isfile(joinpath(path, ".gitignore"))
            @test isfile(joinpath(path, "src", "ThermoCalc.jl"))
            @test isfile(joinpath(path, "test", "Project.toml"))
            @test isfile(joinpath(path, "test", "runtests.jl"))
            @test isfile(joinpath(path, "bin", "thermocalc"))
            @test isfile(joinpath(path, "docs", "Project.toml"))
            @test isfile(joinpath(path, "docs", "make.jl"))
            @test isfile(joinpath(path, "docs", "src", "index.md"))
            @test isfile(joinpath(path, "docs", "src", "api.md"))
            @test isfile(joinpath(path, "benchmarks", "Project.toml"))
            @test isfile(joinpath(path, "benchmarks", "runbenchmarks.jl"))
            @test isfile(joinpath(path, ".github", "workflows", "ci.yml"))
            @test isfile(joinpath(path, "app", "Project.toml"))
            @test isfile(joinpath(path, "app", "src", "ThermoCalcCLI.jl"))

            @test (filemode(joinpath(path, "bin", "thermocalc")) & 0o111) != 0

            # GitHub Actions workflow (0.5.0-b)
            ci = read(joinpath(path, ".github", "workflows", "ci.yml"), String)
            @test occursin("julia-actions/setup-julia", ci)
            @test occursin("'1.13'", ci)

            project = TOML.parsefile(joinpath(path, "Project.toml"))
            @test project["name"] == "ThermoCalc"
            @test project["version"] == "0.1.0"
            @test "test" in project["workspace"]["projects"]
            @test "docs" in project["workspace"]["projects"]
            @test "benchmarks" in project["workspace"]["projects"]
            @test "app" in project["workspace"]["projects"]
            @test !haskey(project, "extras")
            @test !haskey(project, "targets")
            @test !haskey(get(project, "deps", Dict()), "BenchmarkTools")
            @test !haskey(get(project, "deps", Dict()), "Documenter")
            @test !haskey(get(project, "deps", Dict()), "Test")

            test_project = TOML.parsefile(joinpath(path, "test", "Project.toml"))
            @test haskey(test_project["deps"], "ThermoCalc")
            @test haskey(test_project["deps"], "Test")
            @test haskey(test_project["sources"], "ThermoCalc")
            @test test_project["sources"]["ThermoCalc"]["path"] == ".."
            @test test_project["deps"]["ThermoCalc"] == string(spec.uuid)
            @test test_project["deps"]["Test"] == "8dfed614-e22c-5e08-85e1-65c5234f0b40"

            docs_project = TOML.parsefile(joinpath(path, "docs", "Project.toml"))
            @test haskey(docs_project["deps"], "Documenter")
            @test haskey(docs_project["deps"], "ThermoCalc")
            @test haskey(docs_project["sources"], "ThermoCalc")
            @test docs_project["sources"]["ThermoCalc"]["path"] == ".."
            @test docs_project["deps"]["Documenter"] == "e30172f5-a6a5-5a46-863b-614d45cd2de4"
            @test docs_project["deps"]["ThermoCalc"] == string(spec.uuid)

            bench_project = TOML.parsefile(joinpath(path, "benchmarks", "Project.toml"))
            @test haskey(bench_project["deps"], "BenchmarkTools")
            @test haskey(bench_project["deps"], "ThermoCalc")
            @test haskey(bench_project["sources"], "ThermoCalc")
            @test bench_project["sources"]["ThermoCalc"]["path"] == ".."
            @test bench_project["deps"]["BenchmarkTools"] == "6e4b80f9-dd63-53aa-95a3-0cdb28fa8baf"
            @test bench_project["deps"]["ThermoCalc"] == string(spec.uuid)

            # app/Project.toml (0.6.0)
            app_project = TOML.parsefile(joinpath(path, "app", "Project.toml"))
            @test app_project["name"] == "ThermoCalcCLI"
            @test haskey(app_project, "uuid")
            @test app_project["version"] == string(spec.version)
            @test haskey(app_project["deps"], "ThermoCalc")
            @test haskey(app_project["sources"], "ThermoCalc")
            @test app_project["sources"]["ThermoCalc"]["path"] == ".."
            @test haskey(app_project, "apps")
            @test haskey(app_project["apps"], "thermocalc")

            # app/src/ThermoCalcCLI.jl (0.6.0)
            cli_source = read(joinpath(path, "app", "src", "ThermoCalcCLI.jl"), String)
            @test occursin("module ThermoCalcCLI", cli_source)
            @test occursin("using ThermoCalc", cli_source)
            @test occursin("@main", cli_source)

            source = read(joinpath(path, "src", "ThermoCalc.jl"), String)
            @test occursin("module ThermoCalc", source)
            @test occursin("greet()", source)
            @test occursin("Hello from ThermoCalc!", source)
            @test occursin("square(", source)

            test_source = read(joinpath(path, "test", "runtests.jl"), String)
            @test occursin("using Test", test_source)
            @test occursin("using ThermoCalc", test_source)
            @test occursin("=== nothing", test_source)
            @test occursin("square(3)", test_source)

            make_source = read(joinpath(path, "docs", "make.jl"), String)
            @test occursin("using Documenter", make_source)
            @test occursin("makedocs", make_source)
            @test occursin(r"remotes\s*=\s*nothing", make_source)
            @test occursin(r"edit_link\s*=\s*nothing", make_source)
            @test occursin(r"repolink\s*=\s*nothing", make_source)
            @test occursin("doctest", make_source)

            index_source = read(joinpath(path, "docs", "src", "index.md"), String)
            @test occursin("# ThermoCalc", index_source)
            @test occursin("square(3)", index_source)

            api_source = read(joinpath(path, "docs", "src", "api.md"), String)
            @test occursin("@docs", api_source)
            @test occursin("square", api_source)

            bench_source = read(joinpath(path, "benchmarks", "runbenchmarks.jl"), String)
            @test occursin("using BenchmarkTools", bench_source)
            @test occursin("using ThermoCalc", bench_source)
            @test occursin("x = 2", bench_source)
            @test occursin("@benchmark", bench_source)
            @test occursin("square", bench_source)
            @test occursin("BENCHMARK_COMPLETED", bench_source)

            code_load = """
            using ThermoCalc
            @assert ThermoCalc.greet() === nothing
            @assert ThermoCalc.square(3) == 9
            """
            run(`$(Base.julia_cmd()) --startup-file=no --project=$path -e $code_load`)

            code_greet = "using ThermoCalc; ThermoCalc.greet()"
            greet_out = read(
                `$(Base.julia_cmd()) --startup-file=no --project=$path -e $code_greet`,
                String
            )
            @test occursin("Hello from ThermoCalc!", greet_out)

            # `bin/<name>` activates `app/`, and `using ThermoCalc` inside the
            # CLI is resolved via `[sources].path = ".."` — that requires the
            # root `Manifest.toml`. Instantiate first, matching the documented
            # user workflow (Quick start → Pkg.instantiate() → ./bin/<name>).
            withenv(
                "JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing,
            ) do
                run(`$(Base.julia_cmd()) --startup-file=no --project=$path -e 'using Pkg; Pkg.instantiate()'`)
            end

            cli = joinpath(path, "bin", "thermocalc")
            cli_out = withenv(
                "JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing,
            ) do
                read(`$cli`, String)
            end
            @test occursin("ThermoCalc started!", cli_out)
            @test occursin("Hello from ThermoCalc!", cli_out)

            @test verify_project(spec)
        end
    end

    @testset "verify_project: workspace structure" begin
        mktempdir() do parent
            spec = ProjectSpec("WsProbe"; parent=parent)
            create_project(spec)

            proj_path = joinpath(spec.destination, "Project.toml")
            original = read(proj_path, String)

            # 1. Missing "projects" key — verify_project must fail with a
            #    clear message (not a raw KeyError).
            project = TOML.parsefile(proj_path)
            delete!(project["workspace"], "projects")
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 2. "projects" is a string (wrong type).
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["workspace"]["projects"] = "test"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 3. "projects" is a mixed-type array (valid TOML, wrong for us).
            #    Written via raw text replacement because TOML.print may
            #    reject heterogeneous arrays; the array text emitted by
            #    TOML.print for Vector{String} is matched verbatim.
            write(proj_path, replace(original,
                "[\"test\", \"docs\", \"benchmarks\", \"app\"]" => "[\"test\", 123]"))
            @test_throws ErrorException verify_project(spec)

            # 4. Root [deps] is a string (rather than a table).
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["deps"] = "invalid"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 5. Restore — verify_project passes again.
            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    @testset "verify_project: app structure" begin
        mktempdir() do parent
            spec = ProjectSpec("AppStructProbe"; parent=parent,
                initialize_git=false)
            create_project(spec)

            app_proj_path = joinpath(spec.destination, "app", "Project.toml")
            original = read(app_proj_path, String)

            # 1. [apps] section missing.
            project = TOML.parsefile(app_proj_path)
            delete!(project, "apps")
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 2. [apps] present but without the CLI command key.
            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            project["apps"] = Dict{String,Any}()
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 3. [sources] missing the parent-package entry.
            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            delete!(project["sources"], spec.name)
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 4. `name` does not match "<Name>CLI".
            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            project["name"] = "WrongName"
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 5. [apps].<command> is a string, not a table.
            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            project["apps"][lowercase(spec.name)] = "invalid"
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # Restore — passes.
            write(app_proj_path, original)
            @test verify_project(spec)
        end
    end

    @testset "TEST_UUID resolves via Pkg" begin
        mktempdir() do parent
            spec = ProjectSpec("TestUUIDProbe"; parent=parent)
            create_project(spec)

            code = """
            using Pkg
            Pkg.instantiate()
            """
            withenv(
                "JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing,
            ) do
                run(`$(Base.julia_cmd()) --startup-file=no --project=$(spec.destination) -e $code`)
            end

            manifest_path = joinpath(spec.destination, "Manifest.toml")
            @test isfile(manifest_path)

            manifest_content = read(manifest_path, String)
            @test occursin("8dfed614-e22c-5e08-85e1-65c5234f0b40", manifest_content)
            @test occursin("Test", manifest_content)
        end
    end

    @testset "Integration: sub-environments" begin
        mktempdir() do parent
            spec = ProjectSpec("EnvProbe"; parent=parent)
            create_project(spec)

            # One workspace, one instantiate, then switch between members.
            # This replaces two separate mktempdir + Pkg.instantiate cycles
            # with one, cutting ~5 s per run.
            code = """
            using Pkg
            Pkg.instantiate()

            Pkg.activate("docs")
            using Documenter
            using $(spec.name)
            println("docs environment OK")

            Pkg.activate("benchmarks")
            using BenchmarkTools
            using $(spec.name)
            println("benchmarks environment OK")
            """
            out = withenv(
                "JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing,
            ) do
                cd(spec.destination) do
                    read(`$(Base.julia_cmd()) --startup-file=no --project=. -e $code`, String)
                end
            end
            @test occursin("docs environment OK", out)
            @test occursin("benchmarks environment OK", out)
        end
    end

    @testset "Integration: docs build (opt-in)" begin
        if get(ENV, "JULIA_PROJECT_BOOTSTRAP_FULL_DOCS", "0") == "1"
            mktempdir() do parent
                spec = ProjectSpec("DocsProbe"; parent=parent)
                create_project(spec)

                code = """
                using Pkg
                Pkg.instantiate()
                Pkg.activate("docs")
                include("docs/make.jl")
                """
                withenv(
                    "JULIA_LOAD_PATH" => nothing,
                    "JULIA_PROJECT" => nothing,
                ) do
                    cd(spec.destination) do
                        run(`$(Base.julia_cmd()) --startup-file=no --project=. -e $code`)
                    end
                end

                build_dir = joinpath(spec.destination, "docs", "build")
                @test isdir(build_dir)
                @test isfile(joinpath(build_dir, "index.html"))
            end
        end
    end

    @testset "Integration: benchmarks run (opt-in)" begin
        flag = get(ENV, "JULIA_PROJECT_BOOTSTRAP_FULL_BENCHMARKS", "unset")
        @info "BENCHMARKS_RUN_TEST: flag=$flag"
        if flag == "1"
            mktempdir() do parent
                spec = ProjectSpec("BenchProbe"; parent=parent)
                create_project(spec)

                code = """
                using Pkg
                Pkg.instantiate()
                Pkg.activate("benchmarks")
                include("benchmarks/runbenchmarks.jl")
                """
                out = withenv(
                    "JULIA_LOAD_PATH" => nothing,
                    "JULIA_PROJECT" => nothing,
                ) do
                    cd(spec.destination) do
                        read(`$(Base.julia_cmd()) --startup-file=no --project=. -e $code`, String)
                    end
                end
                @test occursin("Benchmarking BenchProbe.square", out)
                @test occursin("BENCHMARK_COMPLETED", out)
            end
        end
    end

    @testset "Integration: refuses existing destination" begin
        mktempdir() do parent
            spec = ProjectSpec("ThermoCalc"; parent=parent)
            create_project(spec)

            @test_throws ArgumentError ProjectSpec("ThermoCalc"; parent=parent)
            @test isfile(joinpath(parent, "ThermoCalc", "Project.toml"))
        end
    end

    @testset "verify_project: dependency structure" begin
        mktempdir() do parent
            spec = ProjectSpec("DepProbe"; parent=parent)
            create_project(spec)

            proj_path = joinpath(spec.destination, "test", "Project.toml")
            original = read(proj_path, String)

            # 1. [sources] entry is a string instead of a table.
            #    Modify via TOML.parsefile + TOML.print — robust against
            #    TOML.jl output formatting differences (nested `[sources.X]`
            #    vs inline `{path = ".."}`).
            project = TOML.parsefile(proj_path)
            project["sources"][spec.name] = "invalid"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 2. [sources] entry missing "path" key (empty table).
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["sources"][spec.name] = Dict{String,Any}()
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 3. [deps] replaced with a string.
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["deps"] = "invalid"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            # 4. Restore — passes.
            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    @testset "Git init policy" begin
        if Sys.which("git") === nothing
            @info "git not found in PATH; skipping Git init policy tests"
        else
            # 1. Default in a clean tempdir → creates .git
            mktempdir() do parent
                spec = ProjectSpec("GitProbe"; parent=parent)
                path = create_project(spec)
                @test spec.initialize_git
                @test isdir(joinpath(path, ".git"))
            end

            # 2. initialize_git=false → no .git
            mktempdir() do parent
                spec = ProjectSpec("GitProbe"; parent=parent, initialize_git=false)
                path = create_project(spec)
                @test !spec.initialize_git
                @test !isdir(joinpath(path, ".git"))
            end

            # 3. Inside existing worktree → skips init (no nested .git)
            mktempdir() do parent
                run(Cmd(["git", "init", "-q", parent]))
                spec = ProjectSpec("GitProbe"; parent=parent)
                path = create_project(spec)
                @test !isdir(joinpath(path, ".git"))   # no nested repo
                @test isdir(joinpath(parent, ".git"))  # parent's repo untouched
            end
        end
    end

    @testset "Git init policy: git not on PATH" begin
        # `Sys.which("git")` reads ENV["PATH"] on every call (no caching).
        # With PATH pointing at an empty directory, `git` is invisible to
        # `create_project`, which must emit `@warn "git not found in PATH"`
        # and still produce a complete project without `.git/`.
        mktempdir() do emptybin
            withenv("PATH" => emptybin) do
                mktempdir() do parent
                    spec = ProjectSpec("NoGitPathProbe"; parent=parent)
                    path = Ref{Any}(nothing)
                    @test_logs (:warn, r"git not found in PATH") match_mode=:any begin
                        path[] = create_project(spec)
                    end
                    @test path[] == spec.destination
                    @test isdir(path[])
                    @test isfile(joinpath(path[], "Project.toml"))
                    @test isfile(joinpath(path[], "src", "NoGitPathProbe.jl"))
                    @test !isdir(joinpath(path[], ".git"))
                end
            end
        end
    end

    # ----- App: `julia -m <Name>CLI` runs the `@main` entry point -----
    # Spans the full chain: `[apps]` registration in `app/Project.toml`,
    # `@main` in `app/src/<Name>CLI.jl`, and `[sources].path = ".."` that
    # resolves the parent package. Requires the workspace to be
    # instantiated first (`Pkg.instantiate()` on the root) so that
    # `using <Name>` inside the CLI resolves through `[sources]`.
    @testset "App: run end-to-end" begin
        mktempdir() do parent
            spec = ProjectSpec("AppRunProbe"; parent=parent,
                initialize_git=false)
            path = create_project(spec)

            withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                run(`$(Base.julia_cmd()) --startup-file=no --project=$path -e 'using Pkg; Pkg.instantiate()'`)
            end

            out = withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$(joinpath(path, "app")) -m AppRunProbeCLI`, String)
            end
            @test occursin("AppRunProbe started!", out)
            @test occursin("Hello from AppRunProbe!", out)
        end
    end

    # ----- App: `bin/<name>` fallback delegates to the same `@main` -----
    @testset "App: bin fallback" begin
        mktempdir() do parent
            spec = ProjectSpec("AppBinProbe"; parent=parent,
                initialize_git=false)
            path = create_project(spec)

            withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                run(`$(Base.julia_cmd()) --startup-file=no --project=$path -e 'using Pkg; Pkg.instantiate()'`)
            end

            cli = joinpath(path, "bin", "appbinprobe")
            out = withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                read(`$cli`, String)
            end
            @test occursin("AppBinProbe started!", out)
            @test occursin("Hello from AppBinProbe!", out)
        end
    end

    # ----- App: `bin/<name>` without `app/` uses the library directly -----
    # With `initialize_app=false` the bin script activates the root project
    # and calls the library, no `[sources]` resolution is needed — so no
    # `Pkg.instantiate()` step is required here.
    @testset "App: bin fallback (no app)" begin
        mktempdir() do parent
            spec = ProjectSpec("BinNoAppProbe"; parent=parent,
                initialize_git=false, initialize_app=false)
            path = create_project(spec)

            @test !isdir(joinpath(path, "app"))

            cli = joinpath(path, "bin", "binnoappprobe")
            out = withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                read(`$cli`, String)
            end
            @test occursin("BinNoAppProbe started!", out)
            @test occursin("Hello from BinNoAppProbe!", out)
        end
    end

    # ----- App: `initialize_app=false` produces no app/ and no "app" in workspace -----
    @testset "App: --no-app" begin
        mktempdir() do parent
            spec = ProjectSpec("NoAppProbe"; parent=parent,
                initialize_git=false, initialize_app=false)
            path = create_project(spec)
            @test !isdir(joinpath(path, "app"))
            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            @test !("app" in proj["workspace"]["projects"])
        end
    end

    # ----- CLI end-to-end: `--no-git` must reach `create_project` -----
    @testset "CLI --no-git end-to-end" begin
        if Sys.which("git") === nothing
            @info "git not found in PATH; skipping CLI --no-git end-to-end"
        else
            cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

            mktempdir() do parent
                out = withenv("JULIA_LOAD_PATH" => nothing,
                    "JULIA_PROJECT" => nothing) do
                    read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new NoGitProbe --path $parent --no-git`, String)
                end
                @test occursin("created successfully", out)
                @test isdir(joinpath(parent, "NoGitProbe"))
                @test !isdir(joinpath(parent, "NoGitProbe", ".git"))
            end
        end
    end

    # ----- CLI end-to-end: `--no-app` must reach `create_project` -----
    @testset "CLI --no-app end-to-end" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new NoAppCliProbe --path $parent --no-app --no-git`, String)
            end
            @test occursin("created successfully", out)
            @test isdir(joinpath(parent, "NoAppCliProbe"))
            @test !isdir(joinpath(parent, "NoAppCliProbe", "app"))
        end
    end

    # ----- CLI --dry-run: preview must reflect actual git/app outcome -----
    @testset "CLI --dry-run output" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new DryProbe --path $parent --dry-run`, String)
            end
            @test occursin("Would create project at:", out)
            @test occursin("DryProbe", out)
            @test occursin("git:", out)
            @test occursin("app:", out)
            @test occursin("initialize (app/)", out)
            @test occursin("src/DryProbe.jl", out)
            @test occursin("bin/dryprobe", out)  # lowercase
            @test !ispath(joinpath(parent, "DryProbe"))
        end

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new DryProbe --path $parent --dry-run --no-git --no-app`, String)
            end
            @test occursin("skip (--no-git)", out)
            @test occursin("skip (--no-app)", out)
        end
    end
end