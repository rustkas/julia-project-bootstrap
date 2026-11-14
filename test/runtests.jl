using Test
using JuliaProjectBootstrap

@testset "JuliaProjectBootstrap" begin
    @test version() == v"0.1.0"
    @test greet() == "JuliaProjectBootstrap is ready!"
end