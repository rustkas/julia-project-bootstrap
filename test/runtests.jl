using Test
using TOML
using UUIDs
using JuliaProjectBootstrap
using JuliaProjectBootstrap: parse_new_args

# Helper: on Windows, a shebang script must be run via julia explicitly.
run_cli_script(script_path::AbstractString) =
    Sys.iswindows() ? `$(Base.julia_cmd()) $script_path` : `$script_path`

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

    # ---------- 0.7.0: profiles and environments ----------

    @testset "validate_profile" begin
        for p in (:full, :package, :scientific, :cli)
            @test validate_profile(p)
        end
        @test_throws ArgumentError validate_profile(:bogus)
    end

    @testset "validate_environments" begin
        @test validate_environments(Set([:test]))
        @test validate_environments(Set([:test, :docs, :benchmarks, :app]))
        @test_throws ArgumentError validate_environments(Set{Symbol}())
        @test_throws ArgumentError validate_environments(Set([:docs]))
        @test_throws ArgumentError validate_environments(Set([:test, :bogus]))
    end

    @testset "PROFILES registry" begin
        @test length(PROFILES) == 4
        @test PROFILES[:full] == Set([:test, :docs, :benchmarks, :app])
        @test PROFILES[:package] == Set([:test])
        @test PROFILES[:scientific] == Set([:test, :docs, :benchmarks])
        @test PROFILES[:cli] == Set([:test, :app])
    end

    # 0.8.0: PROFILES is mutation-resistant; iterate/pairs follow Dict
    # semantics (Pair{Symbol,Set{Symbol}}), not NamedTuple (bare values).
    @testset "PROFILES: mutation-resistant registry" begin
        # getindex returns a fresh Set each time
        a = PROFILES[:package]
        b = PROFILES[:package]
        @test a == b
        @test a !== b
        push!(a, :docs)
        @test PROFILES[:package] == Set([:test])

        # registry itself cannot be mutated
        @test_throws MethodError (PROFILES[:package] = Set([:test, :app]))
        @test_throws MethodError delete!(PROFILES, :full)

        # Dict-style iteration
        entries = collect(PROFILES)
        @test length(entries) == 4
        @test all(p -> p isa Pair{Symbol,Set{Symbol}}, entries)
        @test Set(first.(entries)) ==
            Set([:full, :package, :scientific, :cli])
        for (k, v) in PROFILES
            push!(v, :docs)  # throwaway copy; registry unaffected
        end
        @test PROFILES[:package] == Set([:test])
        @test PROFILES[:full] == Set([:test, :docs, :benchmarks, :app])

        # haskey / keys / length / get unchanged
        @test haskey(PROFILES, :full)
        @test !haskey(PROFILES, :bogus)
        @test length(PROFILES) == 4
        @test sort(collect(keys(PROFILES))) ==
            [:cli, :full, :package, :scientific]
        @test get(PROFILES, :full, nothing) ==
            Set([:test, :docs, :benchmarks, :app])
        @test get(PROFILES, :bogus, nothing) === nothing
    end

    # 0.9.0: scaffold validation, parallel to validate_profile / validate_environments.
    @testset "validate_scaffold" begin
        @test validate_scaffold(:none)
        @test validate_scaffold(:scientific)
        @test_throws ArgumentError validate_scaffold(:bogus)
    end

    @testset "ProjectSpec" begin
        mktempdir() do parent
            spec = ProjectSpec("ThermoCalc"; parent=parent)
            @test spec.name == "ThermoCalc"
            @test spec.version == v"0.1.0"
            @test isabspath(spec.destination)
            @test !ispath(spec.destination)
            @test spec.initialize_git                      # default is true (0.5.0)
            @test spec.profile === :full                   # default is :full (0.7.0)
            @test spec.environments == Set([:test, :docs, :benchmarks, :app])

            spec2 = ProjectSpec("X"; parent=parent, initialize_git=false)
            @test !spec2.initialize_git

            # 0.7.0: `initialize_app` field no longer exists
            @test !hasproperty(spec, :initialize_app)
        end
    end

    @testset "ProjectSpec: profile resolution" begin
        mktempdir() do parent
            for (profile, expected) in (
                (:full, Set([:test, :docs, :benchmarks, :app])),
                (:package, Set([:test])),
                (:scientific, Set([:test, :docs, :benchmarks])),
                (:cli, Set([:test, :app])),
            )
                spec = ProjectSpec("Prof$(profile)"; parent=parent, profile=profile)
                @test spec.profile === profile
                @test spec.environments == expected
            end

            @test_throws ArgumentError ProjectSpec("Bad"; parent=parent, profile=:nope)
        end
    end

    @testset "ProjectSpec: environments override" begin
        mktempdir() do parent
            s = ProjectSpec("Ov"; parent=parent, environments=Set([:test, :docs]))
            @test s.environments == Set([:test, :docs])
            @test s.profile === :full  # informational only

            s = ProjectSpec("Ov2"; parent=parent, profile=:package,
                environments=Set([:test, :app]))
            @test s.profile === :package
            @test s.environments == Set([:test, :app])

            @test_throws ArgumentError ProjectSpec("Ov3"; parent=parent,
                environments=Set{Symbol}())
            @test_throws ArgumentError ProjectSpec("Ov4"; parent=parent,
                environments=Set([:docs]))
        end
    end

    # 0.8.0 regression test: mutating spec.environments must not leak into
    # PROFILES or into the caller's set. This is NOT a fix for ProjectSpec
    # mutability — it only pins the aliasing contract. Full immutability
    # of `environments` is deferred to 1.0.0 (breaking type change).
    @testset "ProjectSpec: no aliasing to PROFILES / caller set" begin
        mktempdir() do parent
            spec = ProjectSpec("IsoA"; parent=parent, initialize_git=false)
            push!(spec.environments, :docs)
            @test PROFILES[:full] == Set([:test, :docs, :benchmarks, :app])

            caller = Set([:test, :app])
            spec2 = ProjectSpec("IsoB"; parent=parent,
                initialize_git=false,
                environments=caller)
            push!(spec2.environments, :docs)
            @test caller == Set([:test, :app])
        end
    end

    # 0.9.0: scaffold is an independent dimension of ProjectSpec.
    @testset "ProjectSpec: scaffold field" begin
        mktempdir() do parent
            s1 = ProjectSpec("S1"; parent=parent, initialize_git=false)
            @test s1.scaffold === :none
            @test s1.environments == Set([:test, :docs, :benchmarks, :app])

            s2 = ProjectSpec("S2"; parent=parent, initialize_git=false,
                scaffold=:scientific)
            @test s2.scaffold === :scientific
            @test s2.environments == Set([:test, :docs, :benchmarks, :app])

            @test_throws ArgumentError ProjectSpec("S3"; parent=parent,
                initialize_git=false, scaffold=:bogus)

            # orthogonal to profile
            s4 = ProjectSpec("S4"; parent=parent, initialize_git=false,
                profile=:package, scaffold=:scientific)
            @test s4.profile === :package
            @test s4.environments == Set([:test])
            @test s4.scaffold === :scientific

            # orthogonal to explicit environments
            s5 = ProjectSpec("S5"; parent=parent, initialize_git=false,
                environments=Set([:test, :docs]),
                scaffold=:scientific)
            @test s5.environments == Set([:test, :docs])
            @test s5.scaffold === :scientific
        end
    end

    # 0.9.1: load_spec builds a ProjectSpec for an existing project on
    # disk. Closes the API gap where the keyword ProjectSpec constructor
    # rejects existing destinations, leaving no public way to call
    # verify_project on a real project.
    @testset "load_spec" begin
        mktempdir() do parent
            # Round-trip: create → load → verify
            spec = ProjectSpec("LoadProbe"; parent=parent,
                initialize_git=false, scaffold=:scientific)
            create_project(spec)
            loaded = load_spec(spec.destination)
            @test loaded.name == spec.name
            @test loaded.uuid == spec.uuid
            @test loaded.version == spec.version
            @test loaded.destination == spec.destination
            @test loaded.environments == spec.environments
            @test loaded.scaffold === :scientific
            @test loaded.initialize_git == false   # always false for existing
            @test loaded.profile === :full         # diagnostic only
            @test verify_project(loaded)

            # :none scaffold round-trip
            spec2 = ProjectSpec("LoadNone"; parent=parent, initialize_git=false)
            create_project(spec2)
            loaded2 = load_spec(spec2.destination)
            @test loaded2.scaffold === :none
            @test verify_project(loaded2)
        end

        # Nonexistent path
        mktempdir() do parent
            err = try load_spec(joinpath(parent, "nope")); nothing catch e; e end
            @test err isa ArgumentError
            @test occursin("does not exist", err.msg)
        end

        # Directory without Project.toml
        mktempdir() do parent
            empty = joinpath(parent, "Empty")
            mkdir(empty)
            err = try load_spec(empty); nothing catch e; e end
            @test err isa ArgumentError
            @test occursin("Project.toml", err.msg)
        end

        # Corrupt Project.toml: missing uuid
        mktempdir() do parent
            spec = ProjectSpec("LoadBad"; parent=parent, initialize_git=false)
            create_project(spec)
            proj_path = joinpath(spec.destination, "Project.toml")
            proj = TOML.parsefile(proj_path)
            delete!(proj, "uuid")
            open(proj_path, "w") do io; TOML.print(io, proj); end
            err = try load_spec(spec.destination); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("missing required key \"uuid\"", err.msg)
        end

        # Unknown env entries are dropped (left for verify to flag)
        mktempdir() do parent
            spec = ProjectSpec("LoadUnk"; parent=parent, initialize_git=false)
            create_project(spec)
            proj_path = joinpath(spec.destination, "Project.toml")
            proj = TOML.parsefile(proj_path)
            push!(proj["workspace"]["projects"], "bogus")
            open(proj_path, "w") do io; TOML.print(io, proj); end
            loaded = load_spec(spec.destination)
            @test !(:bogus in loaded.environments)
            @test loaded.environments == Set([:test, :docs, :benchmarks, :app])
            # verify_project still fails on the bad workspace
            @test_throws ErrorException verify_project(loaded)
        end
    end

    # 1.0.0 (T4-T5): load_spec + verify_project reject an empty workspace
    # or a workspace missing the mandatory :test.
    @testset "load_spec: invalid workspace" begin
        # T4: empty [workspace].projects
        mktempdir() do parent
            spec = ProjectSpec("EmptyProj"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            proj = TOML.parsefile(proj_path)
            proj["workspace"]["projects"] = String[]
            open(proj_path, "w") do io; TOML.print(io, proj); end

            loaded = load_spec(path)
            @test loaded.environments == Set{Symbol}()
            err = try verify_project(loaded); nothing catch e; e end
            @test err isa ArgumentError
            @test occursin("cannot be empty", err.msg)
        end

        # T5: [workspace].projects without :test
        mktempdir() do parent
            spec = ProjectSpec("NoTestProj"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            proj = TOML.parsefile(proj_path)
            proj["workspace"]["projects"] = ["docs", "benchmarks", "app"]
            open(proj_path, "w") do io; TOML.print(io, proj); end

            loaded = load_spec(path)
            @test loaded.environments == Set([:docs, :benchmarks, :app])
            @test !(:test in loaded.environments)
            err = try verify_project(loaded); nothing catch e; e end
            @test err isa ArgumentError
            @test occursin(":test is required", err.msg)
        end
    end

    # 1.0.0 (T6-T7): load_spec gives a meaningful error for malformed
    # [workspace] — not a raw MethodError.
    @testset "load_spec: malformed workspace" begin
        # T6: missing [workspace] entirely
        mktempdir() do parent
            spec = ProjectSpec("NoWsProj"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            proj = TOML.parsefile(proj_path)
            delete!(proj, "workspace")
            open(proj_path, "w") do io; TOML.print(io, proj); end

            # Structural check on the original spec
            err0 = try verify_project(spec); nothing catch e; e end
            @test err0 isa ErrorException
            @test occursin("[workspace]", err0.msg)

            # load_spec: empty environments; verify_project raises ArgumentError
            loaded = load_spec(path)
            @test loaded.environments == Set{Symbol}()
            err = try verify_project(loaded); nothing catch e; e end
            @test err isa ArgumentError
            @test occursin("cannot be empty", err.msg)
        end

        # T7: [workspace] with wrong type (string instead of table)
        mktempdir() do parent
            spec = ProjectSpec("BadWsType"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            proj = TOML.parsefile(proj_path)
            proj["workspace"] = "not a table"
            open(proj_path, "w") do io; TOML.print(io, proj); end

            # load_spec must throw a meaningful error, not MethodError
            err = try load_spec(path); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("[workspace] must be a table", err.msg)

            # verify_project on the original spec also detects it
            err2 = try verify_project(spec); nothing catch e; e end
            @test err2 isa ErrorException
            @test occursin("[workspace] must be a table", err2.msg)
        end
    end

    # 1.0.0 (T8): documents the known limitation from F12 — load_spec
    # cannot recover :scientific scaffold after all three directories
    # are removed, and verify_project cannot detect the loss.
    @testset "load_spec: scaffold loss" begin
        mktempdir() do parent
            spec = ProjectSpec("ScafLoss"; parent=parent, initialize_git=false,
                scaffold=:scientific)
            path = create_project(spec)
            @test verify_project(spec)

            # Remove all three scaffold directories
            for d in ("experiments", "data", "results")
                rm(joinpath(path, d); recursive=true)
            end

            loaded = load_spec(path)
            @test loaded.scaffold === :none
            # verify_project cannot detect the loss — documents the limitation
            @test verify_project(loaded)
        end
    end

    @testset "ProjectSpec: 0.6.0 positional constructor gone" begin
        # 0.7.0 removed `initialize_app`; the 6-arg positional form from
        # 0.6.0 raises MethodError.
        @test_throws MethodError ProjectSpec("X", "/tmp/x", v"0.1.0",
            uuid4(), true, true)
    end

    # 1.0.0 (T1-T3): the positional constructor bypasses keyword
    # validation, but public operations re-validate name/profile/
    # scaffold/environments. Invalid spec → ArgumentError, no filesystem
    # side effects.
    @testset "ProjectSpec validity gate" begin
        mktempdir() do parent
            # T1: empty environments via positional constructor
            dest1 = joinpath(parent, "Bad1")
            spec1 = ProjectSpec("Bad1", dest1, v"0.1.0", uuid4(), false,
                :full, Set{Symbol}(), :none)
            @test_throws ArgumentError verify_project(spec1)
            @test_throws ArgumentError create_project(spec1)
            @test !ispath(dest1)

            # T2: :test removed after construction
            spec2 = ProjectSpec("Bad2"; parent=parent, initialize_git=false)
            delete!(spec2.environments, :test)
            @test_throws ArgumentError verify_project(spec2)
            @test_throws ArgumentError create_project(spec2)

            # T3: unknown environment added after construction
            spec3 = ProjectSpec("Bad3"; parent=parent, initialize_git=false)
            push!(spec3.environments, :bogus)
            @test_throws ArgumentError verify_project(spec3)
            @test_throws ArgumentError create_project(spec3)

            # Positional constructor bypassing validate_name
            spec4 = ProjectSpec("bad name", joinpath(parent, "Bad4"),
                v"0.1.0", uuid4(), false, :full, Set([:test]), :none)
            @test_throws ArgumentError verify_project(spec4)
            @test_throws ArgumentError create_project(spec4)

            # Positional constructor bypassing validate_scaffold
            spec5 = ProjectSpec("Bad5", joinpath(parent, "Bad5"),
                v"0.1.0", uuid4(), false, :full, Set([:test]), :bogus)
            @test_throws ArgumentError verify_project(spec5)
            @test_throws ArgumentError create_project(spec5)

            # Valid spec via positional still works end-to-end
            destok = joinpath(parent, "Good")
            specok = ProjectSpec("Good", destok, v"0.1.0", uuid4(), false,
                :full, Set([:test]), :none)
            path = create_project(specok)
            @test isdir(path)
            @test verify_project(specok)
        end
    end

    @testset "CLI argument parsing" begin
        o = parse_new_args(["ThermoCalc"])
        @test o.name == "ThermoCalc"
        @test o.version == v"0.1.0"
        @test !o.dry_run
        @test !o.no_git
        @test !o.no_app
        @test o.profile === :full    # 0.7.0
        @test o.envs === nothing     # 0.7.0
        @test o.scaffold === :none   # 0.9.0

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

        # Duplicate options are rejected (0.4.2 / 0.5.0 / 0.6.0 / 0.7.0)
        @test_throws ArgumentError parse_new_args(["A", "--path", "/a", "--path", "/b"])
        @test_throws ArgumentError parse_new_args(["A", "--version", "0.2.0", "--version", "0.3.0"])
        @test_throws ArgumentError parse_new_args(["A", "--dry-run", "--dry-run"])
        @test_throws ArgumentError parse_new_args(["A", "--no-git", "--no-git"])
        @test_throws ArgumentError parse_new_args(["A", "--no-app", "--no-app"])
        @test_throws ArgumentError parse_new_args(["A", "--profile", "full", "--profile", "package"])

        # --- 0.7.0: --profile and --env ---
        o = parse_new_args(["X", "--profile", "scientific"])
        @test o.profile === :scientific
        @test o.envs === nothing

        o = parse_new_args(["X", "--env", "test"])
        @test o.envs == [:test]

        o = parse_new_args(["X", "--env", "test", "--env", "docs"])
        @test o.envs == [:test, :docs]

        o = parse_new_args(["X", "--env", "test", "--env", "test"])
        @test o.envs == [:test]  # deduplicated

        o = parse_new_args(["X", "--profile", "full", "--env", "test", "--env", "app"])
        @test o.profile === :full
        @test o.envs == [:test, :app]

        @test_throws ArgumentError parse_new_args(["X", "--profile", "bogus"])
        @test_throws ArgumentError parse_new_args(["X", "--env", "bogus"])
        @test_throws ArgumentError parse_new_args(["X", "--env", "docs"])  # no :test
        @test_throws ArgumentError parse_new_args(["X", "--env", "--dry-run"])
        @test_throws ArgumentError parse_new_args(["X", "--profile", "--dry-run"])

        # --- 0.9.0: --scaffold ---
        o = parse_new_args(["X", "--scaffold", "scientific"])
        @test o.scaffold === :scientific

        o = parse_new_args(["X", "--scaffold", "none"])
        @test o.scaffold === :none

        o = parse_new_args(["X", "--profile", "package", "--scaffold", "scientific"])
        @test o.profile === :package
        @test o.scaffold === :scientific

        o = parse_new_args(["X", "--env", "test", "--env", "docs",
            "--scaffold", "scientific"])
        @test o.envs == [:test, :docs]
        @test o.scaffold === :scientific

        @test_throws ArgumentError parse_new_args(["X", "--scaffold", "bogus"])
        @test_throws ArgumentError parse_new_args(["X", "--scaffold"])
        @test_throws ArgumentError parse_new_args(["X", "--scaffold", "--dry-run"])
        @test_throws ArgumentError parse_new_args(["X", "--scaffold", "scientific",
            "--scaffold", "none"])
    end

    @testset "CLI: --profile" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new ProfPkg --path $parent --profile package --no-git`, String)
            end
            @test occursin("created successfully", out)
            path = joinpath(parent, "ProfPkg")
            @test isdir(joinpath(path, "test"))
            @test !isdir(joinpath(path, "docs"))
            @test !isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
        end
    end

    @testset "CLI: --env" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new EnvProbe --path $parent --env test --env docs --no-git`, String)
            end
            @test occursin("created successfully", out)
            path = joinpath(parent, "EnvProbe")
            @test isdir(joinpath(path, "test"))
            @test isdir(joinpath(path, "docs"))
            @test !isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
        end
    end

    @testset "CLI: --env overrides --profile" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new OverProbe --path $parent --profile full --env test --no-git`, String)
            end
            @test occursin("created successfully", out)
            path = joinpath(parent, "OverProbe")
            @test isdir(joinpath(path, "test"))
            @test !isdir(joinpath(path, "docs"))
            @test !isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
        end
    end

    @testset "CLI: --no-app with --profile" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new NoAppProf --path $parent --profile full --no-app --no-git`, String)
            end
            @test occursin("created successfully", out)
            path = joinpath(parent, "NoAppProf")
            @test isdir(joinpath(path, "test"))
            @test isdir(joinpath(path, "docs"))
            @test isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            @test "test" in proj["workspace"]["projects"]
            @test !("app" in proj["workspace"]["projects"])
        end
    end

    @testset "CLI: unknown --profile/--env" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        for (bad_arg, proj_name) in (("--profile", "BadProf"),
            ("--env", "BadEnv"))
            mktempdir() do parent
                proc = withenv("JULIA_LOAD_PATH" => nothing,
                    "JULIA_PROJECT" => nothing) do
                    run(pipeline(
                        `$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new $proj_name --path $parent $bad_arg bogus`;
                        stdout=devnull, stderr=devnull); wait=false)
                end
                wait(proc)
                @test !success(proc)
                @test !isdir(joinpath(parent, proj_name))
            end
        end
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

            @test Sys.iswindows() || (filemode(joinpath(path, "bin", "thermocalc")) & 0o111) != 0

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

            app_project = TOML.parsefile(joinpath(path, "app", "Project.toml"))
            @test app_project["name"] == "ThermoCalcCLI"
            @test haskey(app_project, "uuid")
            @test app_project["version"] == string(spec.version)
            @test haskey(app_project["deps"], "ThermoCalc")
            @test haskey(app_project["sources"], "ThermoCalc")
            @test app_project["sources"]["ThermoCalc"]["path"] == ".."
            @test haskey(app_project, "apps")
            @test haskey(app_project["apps"], "thermocalc")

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
                read(run_cli_script(cli), String)
            end
            @test occursin("ThermoCalc started!", cli_out)
            @test occursin("Hello from ThermoCalc!", cli_out)

            @test verify_project(spec)
        end
    end

    @testset "Integration: profile package" begin
        mktempdir() do parent
            spec = ProjectSpec("PkgProf"; parent=parent, profile=:package,
                initialize_git=false)
            path = create_project(spec)
            @test isdir(joinpath(path, "src"))
            @test isdir(joinpath(path, "test"))
            @test !isdir(joinpath(path, "docs"))
            @test !isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
            @test isfile(joinpath(path, "bin", "pkgprof"))
            @test verify_project(spec)
            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            @test proj["workspace"]["projects"] == ["test"]
            bin = read(joinpath(path, "bin", "pkgprof"), String)
            @test occursin("Pkg.activate(joinpath(@__DIR__, \"..\"))", bin)
            @test occursin("using PkgProf", bin)
        end
    end

    @testset "Integration: profile scientific" begin
        mktempdir() do parent
            spec = ProjectSpec("SciProf"; parent=parent, profile=:scientific,
                initialize_git=false)
            path = create_project(spec)
            @test isdir(joinpath(path, "test"))
            @test isdir(joinpath(path, "docs"))
            @test isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
            @test verify_project(spec)
            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            @test proj["workspace"]["projects"] == ["test", "docs", "benchmarks"]
            bin = read(joinpath(path, "bin", "sciprof"), String)
            @test occursin("Pkg.activate(joinpath(@__DIR__, \"..\"))", bin)
            @test !occursin("using SciProfCLI", bin)
        end
    end

    @testset "Integration: profile cli" begin
        mktempdir() do parent
            spec = ProjectSpec("CliProf"; parent=parent, profile=:cli,
                initialize_git=false)
            path = create_project(spec)
            @test isdir(joinpath(path, "test"))
            @test isdir(joinpath(path, "app"))
            @test isfile(joinpath(path, "app", "src", "CliProfCLI.jl"))
            @test !isdir(joinpath(path, "docs"))
            @test !isdir(joinpath(path, "benchmarks"))
            @test verify_project(spec)
            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            @test proj["workspace"]["projects"] == ["test", "app"]
            bin = read(joinpath(path, "bin", "cliprof"), String)
            @test occursin("Pkg.activate(joinpath(@__DIR__, \"..\", \"app\"))", bin)
            @test occursin("using CliProfCLI", bin)
        end
    end

    @testset "Integration: profile matrix" begin
        profiles = (
            (:full, Set([:test, :docs, :benchmarks, :app])),
            (:package, Set([:test])),
            (:scientific, Set([:test, :docs, :benchmarks])),
            (:cli, Set([:test, :app])),
        )
        for (profile, expected) in profiles
            mktempdir() do parent
                spec = ProjectSpec("Mat$(profile)"; parent=parent, profile=profile,
                    initialize_git=false)
                path = create_project(spec)
                @test spec.environments == expected
                @test verify_project(spec)
                for env in (:test, :docs, :benchmarks, :app)
                    @test isdir(joinpath(path, String(env))) == (env in expected)
                end
            end
        end
    end

    # 0.9.0: scientific scaffold — four files under three plain directories,
    # none of which is a Pkg environment or appears in [workspace].projects.
    @testset "Integration: scaffold scientific" begin
        mktempdir() do parent
            spec = ProjectSpec("SciProbe"; parent=parent, initialize_git=false,
                scaffold=:scientific)
            path = create_project(spec)
            @test isdir(joinpath(path, "experiments"))
            @test isdir(joinpath(path, "data"))
            @test isdir(joinpath(path, "results"))
            @test isfile(joinpath(path, "experiments", "README.md"))
            @test isfile(joinpath(path, "data", "README.md"))
            @test isfile(joinpath(path, "results", "README.md"))
            @test isfile(joinpath(path, "results", ".gitignore"))
            @test verify_project(spec)

            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            ws = proj["workspace"]["projects"]
            @test !("experiments" in ws)
            @test !("data" in ws)
            @test !("results" in ws)
        end
    end

    # 0.9.0: scaffold=:none (default) produces no scaffold directories.
    @testset "Integration: scaffold none (default)" begin
        mktempdir() do parent
            spec = ProjectSpec("NoneProbe"; parent=parent, initialize_git=false)
            path = create_project(spec)
            @test !isdir(joinpath(path, "experiments"))
            @test !isdir(joinpath(path, "data"))
            @test !isdir(joinpath(path, "results"))
            @test verify_project(spec)
        end
    end

    # 0.9.0: scaffold and environments are independent — :package envs
    # (test only) can coexist with the scientific scaffold.
    @testset "Integration: scaffold scientific + :package" begin
        mktempdir() do parent
            spec = ProjectSpec("SciPkg"; parent=parent, initialize_git=false,
                profile=:package, scaffold=:scientific)
            path = create_project(spec)
            @test isdir(joinpath(path, "test"))
            @test !isdir(joinpath(path, "docs"))
            @test !isdir(joinpath(path, "benchmarks"))
            @test !isdir(joinpath(path, "app"))
            @test isdir(joinpath(path, "experiments"))
            @test isdir(joinpath(path, "data"))
            @test isdir(joinpath(path, "results"))
            @test verify_project(spec)
        end
    end

    @testset "verify_project: workspace structure" begin
        mktempdir() do parent
            spec = ProjectSpec("WsProbe"; parent=parent)
            create_project(spec)

            proj_path = joinpath(spec.destination, "Project.toml")
            original = read(proj_path, String)

            project = TOML.parsefile(proj_path)
            delete!(project["workspace"], "projects")
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["workspace"]["projects"] = "test"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(proj_path, replace(original,
                "[\"test\", \"docs\", \"benchmarks\", \"app\"]" => "[\"test\", 123]"))
            @test_throws ErrorException verify_project(spec)

            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["deps"] = "invalid"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    # 0.7.0 (audit 4.4): the root Project.toml is validated with explicit
    # `haskey` + type checks. A corrupted file must yield a clear
    # "missing required key" / "must be a string" error instead of a raw
    # `KeyError` / `MethodError`.
    @testset "verify_project: root Project.toml structure" begin
        mktempdir() do parent
            spec = ProjectSpec("RootProbe"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            original = read(proj_path, String)

            # 1. missing "name"
            project = TOML.parsefile(proj_path)
            delete!(project, "name")
            open(proj_path, "w") do io; TOML.print(io, project); end
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("missing required key \"name\"", err.msg)

            # 2. missing "uuid"
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            delete!(project, "uuid")
            open(proj_path, "w") do io; TOML.print(io, project); end
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("missing required key \"uuid\"", err.msg)

            # 3. missing "version"
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            delete!(project, "version")
            open(proj_path, "w") do io; TOML.print(io, project); end
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("missing required key \"version\"", err.msg)

            # 4. wrong type for "name" (Int instead of String)
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["name"] = 42
            open(proj_path, "w") do io; TOML.print(io, project); end
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("must be a string", err.msg)

            # 5. Restore — passes.
            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    # 1.0.0 (T13): TOML parse errors are propagated unchanged, not
    # wrapped as ErrorException. Fixes the error taxonomy documented in
    # README: invariant violations → ErrorException, parse/IO → raw.
    @testset "verify_project: TOML parse error is not wrapped" begin
        mktempdir() do parent
            spec = ProjectSpec("TomlBroken"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            write(proj_path, "this is { not valid TOML ]]]\n")
            err = try verify_project(spec); nothing catch e; e end
            @test err !== nothing
            @test !(err isa ErrorException)
            @test err isa TOML.ParserError
        end
    end

    # 0.7.0 (audit 4.5): `[workspace].projects` is validated for
    # duplicates, absolute paths and `..` components — previously only
    # membership (present/absent per environment) was checked.
    @testset "verify_project: workspace duplicates" begin
        mktempdir() do parent
            spec = ProjectSpec("WsDupProbe"; parent=parent, initialize_git=false)
            path = create_project(spec)
            proj_path = joinpath(path, "Project.toml")
            original = read(proj_path, String)

            # 1. Duplicate entries.
            write(proj_path, replace(original,
                "[\"test\", \"docs\", \"benchmarks\", \"app\"]" => "[\"test\", \"test\", \"docs\", \"benchmarks\"]"))
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("duplicate", err.msg)

            # 2. Absolute path.
            abs_path = Sys.iswindows() ? "C:/Windows" : "/etc"
            write(proj_path, replace(original,
                "[\"test\", \"docs\", \"benchmarks\", \"app\"]" => "[\"test\", \"$abs_path\"]"))
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("absolute path", err.msg)

            # 3. ".." component.
            write(proj_path, replace(original,
                "[\"test\", \"docs\", \"benchmarks\", \"app\"]" => "[\"test\", \"../evil\"]"))
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("\"..\"", err.msg)

            # 4. Restore — passes.
            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    # 0.7.1: [workspace].projects must contain exactly the expected
    # environments, in canonical VALID_ENVIRONMENTS order.
    @testset "verify_project: workspace exact membership and order" begin
        mktempdir() do parent
            spec = ProjectSpec("WsExactProbe"; parent=parent,
                initialize_git=false)
            create_project(spec)

            proj_path = joinpath(spec.destination, "Project.toml")
            original = read(proj_path, String)

            # 1. Unexpected workspace entry.
            project = TOML.parsefile(proj_path)
            push!(project["workspace"]["projects"], "unexpected")
            open(proj_path, "w") do io
                TOML.print(io, project)
            end
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("workspace", lowercase(err.msg))

            # 2. Non-canonical order.
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["workspace"]["projects"] =
                ["docs", "test", "benchmarks", "app"]
            open(proj_path, "w") do io
                TOML.print(io, project)
            end
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("order", lowercase(err.msg))

            # 3. Missing expected workspace entry.
            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            pop!(project["workspace"]["projects"])
            open(proj_path, "w") do io
                TOML.print(io, project)
            end
            @test_throws ErrorException verify_project(spec)

            # 4. Restore canonical workspace — passes.
            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    # 0.9.0: verify_project checks scaffold files (scientific) and rejects
    # stray scaffold directories (none) — separately from environments.
    @testset "verify_project: scaffold scientific" begin
        mktempdir() do parent
            spec = ProjectSpec("SciVerify"; parent=parent, initialize_git=false,
                scaffold=:scientific)
            path = create_project(spec)
            @test verify_project(spec)

            # 1. Missing data/README.md
            rm(joinpath(path, "data", "README.md"))
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("data/README.md", err.msg)

            # Restore, then remove results/.gitignore
            write(joinpath(path, "data", "README.md"), "# Data\n")
            @test verify_project(spec)
            rm(joinpath(path, "results", ".gitignore"))
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("results/.gitignore", err.msg)
        end
    end

    @testset "verify_project: scaffold none rejects stray dirs" begin
        mktempdir() do parent
            spec = ProjectSpec("NoSciVerify"; parent=parent,
                initialize_git=false)
            path = create_project(spec)
            @test verify_project(spec)

            mkpath(joinpath(path, "experiments"))
            err = try verify_project(spec); nothing catch e; e end
            @test err isa ErrorException
            @test occursin("experiments", err.msg)
            @test occursin("scaffold is", err.msg)
            rm(joinpath(path, "experiments"); recursive=true)
            @test verify_project(spec)
        end
    end

    # 1.0.0 (T9): user-added files inside scaffold directories must not
    # break verify_project. Only the generated structure is checked.
    @testset "verify_project: user additions do not break verify" begin
        mktempdir() do parent
            spec = ProjectSpec("UserAdd"; parent=parent, initialize_git=false,
                scaffold=:scientific)
            path = create_project(spec)
            @test verify_project(spec)

            # User files and directories
            write(joinpath(path, "experiments", "my_script.jl"),
                "println(\"hi\")\n")
            write(joinpath(path, "data", "measurements.csv"), "t,v\n0,1\n")
            mkpath(joinpath(path, "results", "output"))
            write(joinpath(path, "results", "output", "summary.txt"), "ok\n")

            @test verify_project(spec)

            # Removing a user file also does not break verify
            rm(joinpath(path, "experiments", "my_script.jl"))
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

            project = TOML.parsefile(app_proj_path)
            delete!(project, "apps")
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            project["apps"] = Dict{String,Any}()
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            delete!(project["sources"], spec.name)
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            project["name"] = "WrongName"
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(app_proj_path, original)
            project = TOML.parsefile(app_proj_path)
            project["apps"][lowercase(spec.name)] = "invalid"
            open(app_proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(app_proj_path, original)
            @test verify_project(spec)
        end
    end

    @testset "verify_project: dependency structure" begin
        mktempdir() do parent
            spec = ProjectSpec("DepProbe"; parent=parent)
            create_project(spec)

            proj_path = joinpath(spec.destination, "test", "Project.toml")
            original = read(proj_path, String)

            project = TOML.parsefile(proj_path)
            project["sources"][spec.name] = "invalid"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["sources"][spec.name] = Dict{String,Any}()
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(proj_path, original)
            project = TOML.parsefile(proj_path)
            project["deps"] = "invalid"
            open(proj_path, "w") do io; TOML.print(io, project); end
            @test_throws ErrorException verify_project(spec)

            write(proj_path, original)
            @test verify_project(spec)
        end
    end

    @testset "verify_project: unexpected env" begin
        mktempdir() do parent
            spec = ProjectSpec("UnexpProbe"; parent=parent, profile=:package,
                initialize_git=false)
            path = create_project(spec)
            @test verify_project(spec)

            mkpath(joinpath(path, "docs"))
            @test_throws ErrorException verify_project(spec)
            rm(joinpath(path, "docs"); recursive=true)
            @test verify_project(spec)

            mkpath(joinpath(path, "app"))
            @test_throws ErrorException verify_project(spec)
        end
    end

    @testset "verify_project: missing env" begin
        mktempdir() do parent
            spec = ProjectSpec("MissProbe"; parent=parent, profile=:full,
                initialize_git=false)
            path = create_project(spec)
            rm(joinpath(path, "docs"); recursive=true)
            @test_throws ErrorException verify_project(spec)
        end

        mktempdir() do parent
            spec = ProjectSpec("MissAppProbe"; parent=parent, profile=:full,
                initialize_git=false)
            path = create_project(spec)
            rm(joinpath(path, "app"); recursive=true)
            @test_throws ErrorException verify_project(spec)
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

    @testset "Git init policy" begin
        if Sys.which("git") === nothing
            @info "git not found in PATH; skipping Git init policy tests"
        else
            mktempdir() do parent
                spec = ProjectSpec("GitProbe"; parent=parent)
                path = create_project(spec)
                @test spec.initialize_git
                @test isdir(joinpath(path, ".git"))
            end

            mktempdir() do parent
                spec = ProjectSpec("GitProbe"; parent=parent, initialize_git=false)
                path = create_project(spec)
                @test !spec.initialize_git
                @test !isdir(joinpath(path, ".git"))
            end

            mktempdir() do parent
                run(Cmd(["git", "init", "-q", parent]))
                spec = ProjectSpec("GitProbe"; parent=parent)
                path = create_project(spec)
                @test !isdir(joinpath(path, ".git"))
                @test isdir(joinpath(parent, ".git"))
            end
        end
    end

    @testset "Git init policy: git not on PATH" begin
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
                read(run_cli_script(cli), String)
            end
            @test occursin("AppBinProbe started!", out)
            @test occursin("Hello from AppBinProbe!", out)
        end
    end

    # 0.7.0: `:scientific` profile is the direct replacement for the
    # 0.6.0 `initialize_app=false` (test+docs+benchmarks, no app). The
    # bin script activates the root project and calls the library, so
    # `Pkg.instantiate()` is not required here.
    @testset "App: bin fallback (no app)" begin
        mktempdir() do parent
            spec = ProjectSpec("BinNoAppProbe"; parent=parent,
                initialize_git=false, profile=:scientific)
            path = create_project(spec)

            @test !isdir(joinpath(path, "app"))

            cli = joinpath(path, "bin", "binnoappprobe")
            out = withenv("JULIA_LOAD_PATH" => nothing, "JULIA_PROJECT" => nothing) do
                read(run_cli_script(cli), String)
            end
            @test occursin("BinNoAppProbe started!", out)
            @test occursin("Hello from BinNoAppProbe!", out)
        end
    end

    # 0.7.0: `:scientific` profile is the API analogue of CLI `--no-app`
    # (a `:full` project minus the `:app` environment).
    @testset "App: --no-app" begin
        mktempdir() do parent
            spec = ProjectSpec("NoAppProbe"; parent=parent,
                initialize_git=false, profile=:scientific)
            path = create_project(spec)
            @test !isdir(joinpath(path, "app"))
            proj = TOML.parsefile(joinpath(path, "Project.toml"))
            @test !("app" in proj["workspace"]["projects"])
        end
    end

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

    # 0.9.0: --scaffold reaches create_project and preview_project.
    @testset "CLI: --scaffold" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        # 1. Real generation with :scientific scaffold.
        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new SciCLI --path $parent --scaffold scientific --no-git`, String)
            end
            @test occursin("created successfully", out)
            path = joinpath(parent, "SciCLI")
            @test isdir(joinpath(path, "experiments"))
            @test isdir(joinpath(path, "data"))
            @test isdir(joinpath(path, "results"))
            @test isfile(joinpath(path, "experiments", "README.md"))
            @test isfile(joinpath(path, "results", ".gitignore"))
        end

        # 2. Default :none — no scaffold directories.
        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new NoneCLI --path $parent --no-git`, String)
            end
            @test occursin("created successfully", out)
            path = joinpath(parent, "NoneCLI")
            @test !isdir(joinpath(path, "experiments"))
            @test !isdir(joinpath(path, "data"))
            @test !isdir(joinpath(path, "results"))
        end

        # 3. Invalid --scaffold value exits non-zero, no directory created.
        mktempdir() do parent
            proc = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                run(pipeline(
                    `$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new BadCLI --path $parent --scaffold bogus`;
                    stdout=devnull, stderr=devnull); wait=false)
            end
            wait(proc)
            @test !success(proc)
            @test !isdir(joinpath(parent, "BadCLI"))
        end

        # 4. dry-run shows scaffold: scientific and the four files.
        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new DrySciCLI --path $parent --scaffold scientific --dry-run`, String)
            end
            @test occursin("scaffold: scientific", out)
            @test occursin("experiments/README.md", out)
            @test occursin("data/README.md", out)
            @test occursin("results/README.md", out)
            @test occursin("results/.gitignore", out)
        end
    end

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
            # 0.7.0: preview includes profile and envs
            @test occursin("profile: full", out)
            @test occursin("envs:    test, docs, benchmarks, app", out)
            # 0.9.0: preview includes scaffold
            @test occursin("scaffold: none", out)
            @test !ispath(joinpath(parent, "DryProbe"))
        end

        mktempdir() do parent
            out = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new DryProbe --path $parent --dry-run --no-git --no-app`, String)
            end
            @test occursin("skip (--no-git)", out)
            @test occursin("skip (--no-app)", out)
            @test occursin("profile: full", out)
            @test occursin("envs:    test, docs, benchmarks", out)
            @test occursin("scaffold: none", out)
        end
    end

    # 1.0.0 (T12): --dry-run inside a git worktree correctly previews
    # the "skip git init" outcome when the destination does not yet exist.
    @testset "CLI --dry-run in git worktree" begin
        if Sys.which("git") === nothing
            @info "git not found in PATH; skipping CLI --dry-run in git worktree"
        else
            cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

            mktempdir() do parent
                run(Cmd(["git", "init", "-q", parent]))
                dest = joinpath(parent, "NewProject")

                out = withenv("JULIA_LOAD_PATH" => nothing,
                    "JULIA_PROJECT" => nothing) do
                    read(`$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI new NewProject --path $parent --dry-run`, String)
                end

                @test occursin("Would create project at:", out)
                @test occursin("NewProject", out)
                @test occursin("inside an existing git worktree", out)
                @test !ispath(dest)
            end
        end
    end

    # 1.0.0 (T10-T11): CLI exit codes are part of the contract.
    @testset "CLI: exit codes" begin
        cli_pkg = joinpath(@__DIR__, "..", "JuliaProjectBootstrapCLI")

        function run_cli(args::Vector{String})
            proc = withenv("JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing) do
                run(pipeline(
                    `$(Base.julia_cmd()) --startup-file=no --project=$cli_pkg -m JuliaProjectBootstrapCLI $args`;
                    stdout=devnull, stderr=devnull); wait=false)
            end
            wait(proc)
            return proc
        end

        # --help → exit 0
        proc = run_cli(["--help"])
        @test proc.exitcode == 0

        # --version → exit 0
        proc = run_cli(["--version"])
        @test proc.exitcode == 0

        # Unknown command → exit 2
        proc = run_cli(["bogus-command"])
        @test proc.exitcode == 2

        # Invalid args (unknown --scaffold) → exit 2, no directory
        mktempdir() do parent
            proc = run_cli(["new", "X", "--path", parent,
                "--scaffold", "bogus"])
            @test proc.exitcode == 2
            @test !isdir(joinpath(parent, "X"))
        end

        # Error creating project (destination already exists) → exit 1
        mktempdir() do parent
            proc1 = run_cli(["new", "Dup", "--path", parent, "--no-git"])
            @test proc1.exitcode == 0
            @test isdir(joinpath(parent, "Dup"))

            proc2 = run_cli(["new", "Dup", "--path", parent, "--no-git"])
            @test proc2.exitcode == 1
        end
    end

end