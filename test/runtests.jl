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
        end
    end

    @testset "CLI argument parsing" begin
        # Defaults
        o = parse_new_args(["ThermoCalc"])
        @test o.name == "ThermoCalc"
        @test o.version == v"0.1.0"
        @test !o.dry_run

        # --version
        o = parse_new_args(["ThermoCalc", "--version", "0.2.0"])
        @test o.version == v"0.2.0"

        # --path
        o = parse_new_args(["ThermoCalc", "--path", "/tmp"])
        @test o.parent == "/tmp"

        # --dry-run
        o = parse_new_args(["ThermoCalc", "--dry-run"])
        @test o.dry_run

        # Errors
        @test_throws Exception parse_new_args(String[])
        @test_throws Exception parse_new_args(["A", "B"])
        @test_throws Exception parse_new_args(["A", "--version", "bad"])
        @test_throws Exception parse_new_args(["A", "--unknown"])
    end

    @testset "Integration: create and verify" begin
        mktempdir() do parent
            spec = ProjectSpec("ThermoCalc"; parent=parent)
            path = create_project(spec)

            # Directories
            @test isdir(path)
            @test isdir(joinpath(path, "src"))
            @test isdir(joinpath(path, "test"))
            @test isdir(joinpath(path, "bin"))

            # Files
            @test isfile(joinpath(path, "Project.toml"))
            @test isfile(joinpath(path, "README.md"))
            @test isfile(joinpath(path, ".gitignore"))
            @test isfile(joinpath(path, "src", "ThermoCalc.jl"))
            @test isfile(joinpath(path, "test", "Project.toml"))
            @test isfile(joinpath(path, "test", "runtests.jl"))
            @test isfile(joinpath(path, "bin", "thermocalc"))

            # CLI must be executable
            @test (filemode(joinpath(path, "bin", "thermocalc")) & 0o111) != 0

            # Root Project.toml
            project = TOML.parsefile(joinpath(path, "Project.toml"))
            @test project["name"] == "ThermoCalc"
            @test project["version"] == "0.1.0"
            @test project["workspace"]["projects"] == ["test"]
            @test !haskey(project, "extras")
            @test !haskey(project, "targets")

            # Test project
            test_project = TOML.parsefile(joinpath(path, "test", "Project.toml"))
            @test haskey(test_project["deps"], "ThermoCalc")
            @test haskey(test_project["deps"], "Test")
            @test haskey(test_project["sources"], "ThermoCalc")
            @test test_project["sources"]["ThermoCalc"]["path"] == ".."

            # Source module
            source = read(joinpath(path, "src", "ThermoCalc.jl"), String)
            @test occursin("module ThermoCalc", source)
            @test occursin("greet()", source)
            @test occursin("Hello from ThermoCalc!", source)

            # Test file
            test_source = read(joinpath(path, "test", "runtests.jl"), String)
            @test occursin("using Test", test_source)
            @test occursin("using ThermoCalc", test_source)
            @test occursin("=== nothing", test_source)

            # Module loads, greet() returns nothing
            code_load = """
            using ThermoCalc
            @assert ThermoCalc.greet() === nothing
            """
            run(`$(Base.julia_cmd()) --startup-file=no --project=$path -e $code_load`)

            # greet() prints the expected line
            code_greet = "using ThermoCalc; ThermoCalc.greet()"
            greet_out = read(
                `$(Base.julia_cmd()) --startup-file=no --project=$path -e $code_greet`,
                String
            )
            @test occursin("Hello from ThermoCalc!", greet_out)

            # CLI runs and produces the expected output.
            # Pkg.test() restricts JULIA_LOAD_PATH for isolation,
            # so unset it for the subprocess to get default @stdlib.
            cli = joinpath(path, "bin", "thermocalc")
            cli_out = withenv(
                "JULIA_LOAD_PATH" => nothing,
                "JULIA_PROJECT" => nothing,
            ) do
                read(`$cli`, String)
            end
            @test occursin("ThermoCalc started!", cli_out)
            @test occursin("Hello from ThermoCalc!", cli_out)

            # verify_project passes on the generated project
            @test verify_project(spec)
        end
    end

       @testset "TEST_UUID resolves via Pkg" begin
        mktempdir() do parent
            spec = ProjectSpec("TestUUIDProbe"; parent=parent)
            create_project(spec)

            # Сгенерированный тестовый проект должен разрешаться Pkg:
            # если TEST_UUID неверный, instantiate упадёт.
            # Не вызываем Pkg.activate(".") — под Pkg.test() cwd родителя
            # указывает на <generator>/test/, и "." активирует не тот проект.
            # --project= уже активирует целевой проект при старте.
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

    @testset "Integration: refuses existing destination" begin
        mktempdir() do parent
            spec = ProjectSpec("ThermoCalc"; parent=parent)
            create_project(spec)

            @test_throws ArgumentError ProjectSpec("ThermoCalc"; parent=parent)
            @test isfile(joinpath(parent, "ThermoCalc", "Project.toml"))
        end
    end

end