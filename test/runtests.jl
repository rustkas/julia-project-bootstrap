using Test
using TOML
using JuliaProjectBootstrap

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
                "JULIA_PROJECT"   => nothing,
            ) do
                read(`$cli`, String)
            end
            @test occursin("ThermoCalc started!", cli_out)
            @test occursin("Hello from ThermoCalc!", cli_out)

            # verify_project passes on the generated project
            @test verify_project(spec)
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