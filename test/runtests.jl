using Test
using JuMP
using JCGEBlocks
using JCGECore
using JCGERuntime
import Ipopt

function contains_expression_reference(expr, reference_type, name::Symbol)
    expr isa reference_type && return getfield(expr, :name) == name
    expr isa JCGECore.EquationExpr || return false
    for field in fieldnames(typeof(expr))
        value = getfield(expr, field)
        if value isa JCGECore.EquationExpr
            contains_expression_reference(value, reference_type, name) && return true
        elseif value isa AbstractVector
            any(item -> item isa JCGECore.EquationExpr &&
                contains_expression_reference(item, reference_type, name), value) && return true
        end
    end
    return false
end

@testset "JCGEBlocks" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1, :a2], [:lab], [:hh])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1, :a2 => :g2))
    params = (
        b = Dict(:a1 => 1.0, :a2 => 1.0),
        beta = Dict((:lab, :a1) => 1.0, (:lab, :a2) => 1.0),
        ay = Dict(:a1 => 1.0, :a2 => 1.0),
        ax = Dict(
            (:g1, :a1) => 0.0, (:g2, :a1) => 0.0,
            (:g1, :a2) => 0.0, (:g2, :a2) => 0.0,
        ),
    )
    block = JCGEBlocks.ProductionBlock(:prod, Symbol[], Symbol[], Symbol[], :cd_leontief, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ProductionCDBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        b = Dict(:a1 => 1.0),
        beta = Dict((:lab, :a1) => 1.0),
    )
    block = JCGEBlocks.ProductionBlock(:cd_prod, Symbol[], Symbol[], Symbol[], :cd, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks production positive lower bound" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        b = Dict(:a1 => 1.0),
        beta = Dict((:lab, :a1) => 1.0),
        ay = Dict(:a1 => 1.0),
        ax = Dict((:g1, :a1) => 0.0),
        positive_lower = 1.0e-9,
    )
    block = JCGEBlocks.ProductionBlock(:production_lower, Symbol[], Symbol[], Symbol[], :cd_leontief, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model = JuMP.Model())
    JCGECore.build!(block, ctx, spec)
    @test JuMP.lower_bound(ctx.variables[JCGEBlocks.global_var(:Z, :a1)]) == 1.0e-9
    @test JuMP.lower_bound(ctx.variables[JCGEBlocks.global_var(:F, :lab, :a1)]) == 1.0e-9
    @test JuMP.lower_bound(ctx.variables[JCGEBlocks.global_var(:pq, :g1)]) == 1.0e-9
    @test JuMP.lower_bound(ctx.variables[JCGEBlocks.global_var(:X, :g1, :a1)]) == 0.0
end

@testset "JCGEBlocks.FactorSupplyBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab, :cap], [:hh])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (FF = Dict(:lab => 10.0, :cap => 5.0),)
    block = JCGEBlocks.FactorSupplyBlock(:factor_supply, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.HouseholdDemandCDBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        FF = Dict(:lab => 10.0),
        alpha = Dict(:g1 => 0.6, :g2 => 0.4),
    )
    block = JCGEBlocks.HouseholdDemandBlock(:hh_simple, Symbol[], Symbol[], Symbol[], :cd, :X, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.HouseholdDemandCDXpBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        FF = Dict(:lab => 10.0),
        alpha = Dict(:g1 => 0.6, :g2 => 0.4),
    )
    block = JCGEBlocks.HouseholdDemandBlock(:hh_agg, Symbol[], Symbol[], Symbol[], :cd, :Xp, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.HouseholdDemandCDHHBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        FF = Dict((:lab, :hh1) => 10.0),
        ssp = Dict(:hh1 => 0.2),
        tau_d = Dict(:hh1 => 0.1),
        alpha = Dict((:g1, :hh1) => 0.6, (:g2, :hh1) => 0.4),
    )
    block = JCGEBlocks.HouseholdDemandBlock(:hh, [:hh1], Symbol[], Symbol[], :cd, :Xp, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.HouseholdDemandCDXpRegionalBlock" begin
    sets = JCGECore.Sets([:g1_r1], [:a1_r1], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    params = (
        FF = Dict(:lab_r1 => 10.0),
        alpha = Dict(:g1_r1 => 1.0),
    )
    block = JCGEBlocks.household_demand_regional(:hh_r, [:g1_r1], [:lab_r1], :r1; params=params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.GoodsMarketClearingBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1, :a2], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1, :a2 => :g2))
    block = JCGEBlocks.GoodsMarketClearingBlock(:goods_mkt, Symbol[])
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.FactorMarketClearingBlock" begin
    sets = JCGECore.Sets([:g1], [:a1, :a2], [:lab, :cap], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1, :a2 => :g1))
    params = (FF = Dict(:lab => 10.0, :cap => 5.0),)
    block = JCGEBlocks.FactorMarketClearingBlock(:factor_mkt, Symbol[], Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.CompositeMarketClearingBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1, :a2], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1, :a2 => :g2))
    block = JCGEBlocks.CompositeMarketClearingBlock(:comp_mkt, Symbol[], Symbol[])
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.MarketClearingBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1, :a2], [:lab], [:hh1, :hh2])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1, :a2 => :g2))
    block = JCGEBlocks.MarketClearingBlock(:mkt, Symbol[], Symbol[])
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.PriceEqualityBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    block = JCGEBlocks.PriceEqualityBlock(:price_eq, Symbol[])
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ExchangeRateLinkBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    block = JCGEBlocks.ExchangeRateLinkBlock(:xr_link, Symbol[])
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ExchangeRateLinkRegionBlock" begin
    sets = JCGECore.Sets([:g1_r1], [:a1_r1], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    block = JCGEBlocks.exchange_rate_link_region(:xr_region, [:g1_r1], :r1)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.MonopolyRentBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (eta = Dict(:g1 => 0.7),)
    block = JCGEBlocks.monopoly_rent(:rent, [:g1], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ImportQuotaBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (Mquota = Dict(:g1 => 10.0),)
    block = JCGEBlocks.import_quota(:quota, [:g1], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.PriceLinkBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        pWe = Dict(:g1 => 1.0, :g2 => 1.0),
        pWm = Dict(:g1 => 1.0, :g2 => 1.0),
    )
    block = JCGEBlocks.PriceLinkBlock(:prices, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.NumeraireBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    block = JCGEBlocks.NumeraireBlock(:num, :factor, :lab, 1.0)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks price-index numeraire" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    block = JCGEBlocks.NumeraireBlock(:num, :price_index, :P_HH_COMMON, 1.0)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms,
        JCGECore.ClosureSpec(:P_HH_COMMON; kind=:price_index),
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    JCGECore.build!(block, ctx, spec)
    @test JuMP.is_fixed(ctx.variables[:P_HH_COMMON])
    @test JuMP.fix_value(ctx.variables[:P_HH_COMMON]) == 1.0
end

@testset "JCGEBlocks.RegionalPriceIndexBlock" begin
    sets = JCGECore.Sets([:g1_r1, :g1_r2], [:a1_r1, :a1_r2], [:lab_r1, :lab_r2], [:hh1, :hh2])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1, :a1_r2 => :g1_r2))
    params = (
        weight = Dict((:g1_r1, :r1) => 1.0, (:g1_r2, :r2) => 1.0),
        common_weight = Dict(:r1 => 0.5, :r2 => 0.5),
        positive_lower = 1.0e-8,
    )
    block = JCGEBlocks.regional_price_index(
        :regional_cpi,
        [:r1, :r2],
        Dict(:r1 => [:g1_r1], :r2 => [:g1_r2]);
        price_var=:p,
        index_var=:P_HH,
        common_index_var=:P_HH_COMMON,
        params=params,
    )
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms,
        JCGECore.ClosureSpec(:P_HH_COMMON; kind=:price_index),
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    JCGECore.build!(block, ctx, spec)
    JCGERuntime.compile_equations!(ctx; params=params)
    @test haskey(ctx.variables, :P_HH_r1)
    @test haskey(ctx.variables, :P_HH_r2)
    @test haskey(ctx.variables, :P_HH_COMMON)
    @test length(ctx.equations) == 3
end

@testset "JCGEBlocks.RegionalFactorAvailabilityBlock" begin
    sets = JCGECore.Sets([:g1_r1], [:a1_r1, :a2_r1], [:lab_r1, :cap_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1, :a2_r1 => :g1_r1))
    params = (
        endowment = Dict(:lab_r1 => 10.0, :cap_r1 => 5.0),
        real_price = Dict(:lab_r1 => 1.0, :cap_r1 => 1.0),
        positive_lower = 1.0e-8,
    )
    block = JCGEBlocks.regional_factor_availability(
        :regional_factors,
        [:r1],
        Dict(:r1 => [:lab_r1, :cap_r1]),
        Dict(:r1 => [:a1_r1, :a2_r1]);
        params=params,
    )
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W),
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    JCGECore.build!(block, ctx, spec)
    JCGERuntime.compile_equations!(ctx; params=params)
    @test haskey(ctx.variables, :F_lab_r1_a1_r1)
    @test haskey(ctx.variables, :pf_cap_r1)
    @test count(eq -> eq.tag == :factor_availability, ctx.equations) == 2
    @test count(eq -> eq.tag == :fixed_real_factor_price, ctx.equations) == 2
end

@testset "JCGEBlocks.MultiRegionTradeBlock" begin
    sets = JCGECore.Sets([:g_r1, :g_r2], [:a_r1, :a_r2], [:lab_r1, :lab_r2], [:hh])
    mappings = JCGECore.Mappings(Dict(:a_r1 => :g_r1, :a_r2 => :g_r2))
    routes = [
        JCGEBlocks.trade_route(:g_r1_r1, :g, :r1, :r1),
        JCGEBlocks.trade_route(:g_r1_r2, :g, :r1, :r2),
        JCGEBlocks.trade_route(:g_r2_r1, :g, :r2, :r1),
        JCGEBlocks.trade_route(:g_r2_r2, :g, :r2, :r2),
        JCGEBlocks.trade_route(:g_row_r1, :g, :ROW, :r1),
        JCGEBlocks.trade_route(:g_r1_row, :g, :r1, :ROW),
    ]
    params = (
        armington_scale = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.0),
        armington_share = Dict(
            :g_r1_r1 => 0.6, :g_r2_r1 => 0.2, :g_row_r1 => 0.2,
            :g_r1_r2 => 0.3, :g_r2_r2 => 0.7,
        ),
        armington_exponent = Dict((:g, :r1) => 0.0, (:g, :r2) => 0.5),
        cet_scale = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.0),
        cet_share = Dict(
            :g_r1_r1 => 0.6, :g_r1_r2 => 0.2, :g_r1_row => 0.2,
            :g_r2_r1 => 0.3, :g_r2_r2 => 0.7,
        ),
        cet_exponent = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.5),
        output_tax = Dict((:g, :r1) => 0.0, (:g, :r2) => 0.0),
        delivery_wedge = Dict(route.id => 1.0 for route in routes),
        world_price = Dict(:g_row_r1 => 1.0, :g_r1_row => 1.0),
        inventory_change = Dict(:g_r1 => 0.0, :g_r2 => 0.0),
        positive_lower = 1.0e-8,
    )
    trade = JCGEBlocks.multiregion_trade(
        :bilateral_trade,
        [:r1, :r2],
        routes,
        Dict((:g, :r1) => :g_r1, (:g, :r2) => :g_r2);
        params=params,
    )
    external = JCGEBlocks.regional_external_account(:external, [:r1, :r2], routes)
    pool = JCGEBlocks.regional_investment_pool(
        :investment_pool,
        [:r1, :r2],
        Dict(:r1 => [:g_r1], :r2 => [:g_r2]);
        params=params,
    )
    ms = JCGECore.ModelSpec(Any[trade, external, pool], sets, mappings)
    pool_check = JCGEBlocks.closure_condition(pool, :investment_pool_clearing)
    closure = JCGECore.ClosureSpec(:W;
        condition_roles=Dict(pool_check => :accounting_check))
    spec = JCGECore.RunSpec("BlocksTest", ms, closure,
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    JCGECore.build!(trade, ctx, spec)
    JCGECore.build!(external, ctx, spec)
    JCGECore.build!(pool, ctx, spec)
    JCGERuntime.compile_equations!(ctx; params=params, closure=spec.closure)
    @test haskey(ctx.variables, :T_g_r1_r2)
    @test haskey(ctx.variables, :FSAV_r1)
    @test count(eq -> eq.tag == :cet_quantity, ctx.equations) == 2
    @test count(eq -> eq.tag == :armington_cobb_douglas, ctx.equations) == 1
    @test count(eq -> eq.tag == :regional_external_balance, ctx.equations) == 2
    @test count(eq -> eq.tag == :regional_investment_funding, ctx.equations) == 2
    @test count(eq -> eq.tag == :investment_pool_clearing, ctx.equations) == 1
    pool_equation = only(filter(eq -> eq.tag == :investment_pool_clearing, ctx.equations))
    @test pool_equation.payload.closure_condition == pool_check
    @test pool_equation.payload.condition_role == :accounting_check
    @test pool_equation.payload.constraint === nothing
end

@testset "JCGEBlocks calibrated multi-region closure blocks" begin
    sets = JCGECore.Sets([:g_r1, :g_r2], [:a_r1, :a_r2], [:lab_r1, :lab_r2], [:hh])
    mappings = JCGECore.Mappings(Dict(:a_r1 => :g_r1, :a_r2 => :g_r2))
    regions = [:r1, :r2]
    goods = Dict(:r1 => [:g_r1], :r2 => [:g_r2])
    activities = Dict(:r1 => [:a_r1], :r2 => [:a_r2])
    factors = Dict(:r1 => [:lab_r1], :r2 => [:lab_r2])
    routes = [
        JCGEBlocks.trade_route(:g_r1_r1, :g, :r1, :r1),
        JCGEBlocks.trade_route(:g_r1_r2, :g, :r1, :r2),
        JCGEBlocks.trade_route(:g_r2_r1, :g, :r2, :r1),
        JCGEBlocks.trade_route(:g_r2_r2, :g, :r2, :r2),
    ]
    params = (
        positive_lower = 1.0e-8,
        ssp = Dict(:r1 => 0.1, :r2 => 0.1),
        alpha = Dict((:g_r1, :r1) => 1.0, (:g_r2, :r2) => 1.0),
        tau_d = Dict(:r1 => 0.0, :r2 => 0.0),
        tau_z = Dict(:g_r1 => 0.0, :g_r2 => 0.0),
        mu = Dict((:g_r1, :r1) => 1.0, (:g_r2, :r2) => 1.0),
        ssg = Dict(:r1 => -0.2, :r2 => -0.2),
        quantity = Dict(:g_r1 => 2.0, :g_r2 => 3.0),
        inventory_change = Dict(:g_r1 => 0.2, :g_r2 => -0.1),
        armington_scale = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.0),
        armington_share = Dict(
            :g_r1_r1 => 0.6, :g_r2_r1 => 0.4,
            :g_r1_r2 => 0.3, :g_r2_r2 => 0.7,
        ),
        armington_exponent = Dict((:g, :r1) => 0.0, (:g, :r2) => 0.0),
        cet_scale = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.0),
        cet_share = Dict(
            :g_r1_r1 => 0.6, :g_r1_r2 => 0.4,
            :g_r2_r1 => 0.3, :g_r2_r2 => 0.7,
        ),
        cet_exponent = Dict((:g, :r1) => 1.5, (:g, :r2) => 1.5),
        output_tax = Dict((:g, :r1) => 0.0, (:g, :r2) => 0.0),
        delivery_wedge = Dict(route.id => 1.0 for route in routes),
        world_price = Dict{Symbol,Float64}(),
    )
    inventory = JCGEBlocks.inventory_treatment(:stock_change)
    blocks = Any[
        JCGEBlocks.regional_private_saving_income(:saving, regions, factors, activities; params=params),
        JCGEBlocks.regional_household_income_demand(:household, regions, goods, factors, activities; params=params),
        JCGEBlocks.regional_government_demand(:government, regions, goods, factors, activities; params=params),
        JCGEBlocks.regional_fixed_investment_demand(:investment_demand, regions, goods; params=params),
        JCGEBlocks.regional_composite_market_clearing(:market, regions, goods, activities;
            inventory=inventory, params=params),
        JCGEBlocks.multiregion_trade(:trade, regions, routes,
            Dict((:g, :r1) => :g_r1, (:g, :r2) => :g_r2);
            inventory=inventory, params=params),
        JCGEBlocks.regional_investment_pool(:pool, regions, goods;
            inventory=inventory, params=params),
    ]
    ms = JCGECore.ModelSpec(blocks, sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:P_HH_COMMON; kind=:price_index),
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    for block in blocks
        JCGECore.build!(block, ctx, spec)
    end
    JCGERuntime.compile_equations!(ctx; params=params)
    @test haskey(ctx.variables, :Sp_r1)
    @test haskey(ctx.variables, :Xg_g_r2)
    @test haskey(ctx.variables, :Xv_g_r1)
    @test count(eq -> eq.tag == :regional_composite_market, ctx.equations) == 2
    @test count(eq -> eq.tag == :regional_private_saving, ctx.equations) == 2
    @test count(eq -> eq.tag == :regional_government_demand, ctx.equations) == 2
end

@testset "JCGEBlocks inventory treatments" begin
    sets = JCGECore.Sets([:g_r1, :g_r2], [:a_r1, :a_r2], [:lab_r1, :lab_r2], [:hh])
    mappings = JCGECore.Mappings(Dict(:a_r1 => :g_r1, :a_r2 => :g_r2))
    regions = [:r1, :r2]
    goods = Dict(:r1 => [:g_r1], :r2 => [:g_r2])
    activities = Dict(:r1 => [:a_r1], :r2 => [:a_r2])
    routes = [
        JCGEBlocks.trade_route(:g_r1_r1, :g, :r1, :r1),
        JCGEBlocks.trade_route(:g_r1_r2, :g, :r1, :r2),
        JCGEBlocks.trade_route(:g_r2_r1, :g, :r2, :r1),
        JCGEBlocks.trade_route(:g_r2_r2, :g, :r2, :r2),
    ]
    params = (
        positive_lower = 1.0e-8,
        inventory_change = Dict(:g_r1 => 0.2, :g_r2 => -0.1),
        armington_scale = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.0),
        armington_share = Dict(
            :g_r1_r1 => 0.6, :g_r2_r1 => 0.4,
            :g_r1_r2 => 0.3, :g_r2_r2 => 0.7,
        ),
        armington_exponent = Dict((:g, :r1) => 0.0, (:g, :r2) => 0.0),
        cet_scale = Dict((:g, :r1) => 1.0, (:g, :r2) => 1.0),
        cet_share = Dict(
            :g_r1_r1 => 0.6, :g_r1_r2 => 0.4,
            :g_r2_r1 => 0.3, :g_r2_r2 => 0.7,
        ),
        cet_exponent = Dict((:g, :r1) => 1.5, (:g, :r2) => 1.5),
        output_tax = Dict((:g, :r1) => 0.0, (:g, :r2) => 0.0),
        delivery_wedge = Dict(route.id => 1.0 for route in routes),
        world_price = Dict{Symbol,Float64}(),
    )

    function multiregion_inventory_context(treatment)
        market = JCGEBlocks.regional_composite_market_clearing(
            :market, regions, goods, activities; inventory=treatment, params=params)
        trade = JCGEBlocks.multiregion_trade(
            :trade, regions, routes,
            Dict((:g, :r1) => :g_r1, (:g, :r2) => :g_r2);
            inventory=treatment, params=params)
        pool = JCGEBlocks.regional_investment_pool(
            :pool, regions, goods; inventory=treatment, params=params)
        spec = JCGECore.RunSpec(
            "BlocksTest",
            JCGECore.ModelSpec(Any[market, trade, pool], sets, mappings),
            JCGECore.ClosureSpec(:W),
            JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()),
        )
        ctx = JCGERuntime.KernelContext(model=JuMP.Model())
        for block in spec.model.blocks
            JCGECore.build!(block, ctx, spec)
        end
        JCGERuntime.compile_equations!(ctx; params=params)
        return ctx
    end

    stock = multiregion_inventory_context(JCGEBlocks.inventory_treatment(:stock_change))
    stock_market = first(filter(eq -> eq.tag == :regional_composite_market, stock.equations))
    stock_trade = first(filter(eq -> eq.tag == :cet_quantity, stock.equations))
    stock_pool = first(filter(eq -> eq.tag == :regional_investment_spending, stock.equations))
    @test !contains_expression_reference(stock_market.payload.expr, JCGECore.EParam, :inventory_change)
    @test contains_expression_reference(stock_trade.payload.expr, JCGECore.EParam, :inventory_change)
    @test contains_expression_reference(stock_pool.payload.expr, JCGECore.EParam, :inventory_change)

    marketed = multiregion_inventory_context(JCGEBlocks.inventory_treatment(:marketed_demand))
    marketed_market = first(filter(eq -> eq.tag == :regional_composite_market, marketed.equations))
    marketed_trade = first(filter(eq -> eq.tag == :cet_quantity, marketed.equations))
    marketed_pool = first(filter(eq -> eq.tag == :regional_investment_spending, marketed.equations))
    @test contains_expression_reference(marketed_market.payload.expr, JCGECore.EParam, :inventory_change)
    @test !contains_expression_reference(marketed_trade.payload.expr, JCGECore.EParam, :inventory_change)
    @test contains_expression_reference(marketed_pool.payload.expr, JCGECore.EParam, :inventory_change)

    stock_treatment = JCGEBlocks.inventory_treatment(:stock_change)
    market = JCGEBlocks.regional_composite_market_clearing(
        :market, regions, goods, activities; inventory=stock_treatment, params=params)
    trade = JCGEBlocks.multiregion_trade(
        :trade, regions, routes,
        Dict((:g, :r1) => :g_r1, (:g, :r2) => :g_r2);
        inventory=JCGEBlocks.inventory_treatment(:marketed_demand), params=params)
    pool = JCGEBlocks.regional_investment_pool(
        :pool, regions, goods; inventory=stock_treatment, params=params)
    inconsistent = JCGECore.RunSpec(
        "BlocksTest",
        JCGECore.ModelSpec(Any[market, trade, pool], sets, mappings),
        JCGECore.ClosureSpec(:W),
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()),
    )
    @test_throws ErrorException JCGECore.build!(market, JCGERuntime.KernelContext(), inconsistent)
end

@testset "JCGEBlocks single-region inventory treatments" begin
    sets = JCGECore.Sets([:g], [:a], [:lab], [:hh])
    mappings = JCGECore.Mappings(Dict(:a => :g))
    params = (
        traded = [:g],
        nontraded = [:g],
        dstr = Dict(:g => 0.1),
        at = Dict(:g => 1.0),
        gamma = Dict(:g => 0.5),
        rhot = Dict(:g => 1.5),
        depr = Dict(:a => 0.1),
        kio = Dict(:a => 1.0),
        imat = Dict((:a, :a) => 1.0),
    )

    function single_region_inventory_context(treatment)
        blocks = Any[
            JCGEBlocks.absorption_sales(:sales, [:g], params; inventory=treatment),
            JCGEBlocks.cet_xxd_e(:cet, [:g], params; inventory=treatment),
            JCGEBlocks.nontraded_supply(:nontraded, [:g], params; inventory=treatment),
            JCGEBlocks.inventory_demand(:inventory_demand, [:g], params; inventory=treatment),
            JCGEBlocks.savings_investment(:saving_investment, [:a], [:g], params; inventory=treatment),
            JCGEBlocks.final_demand_clearing(:market, [:g], params; inventory=treatment),
        ]
        spec = JCGECore.RunSpec(
            "BlocksTest",
            JCGECore.ModelSpec(blocks, sets, mappings),
            JCGECore.ClosureSpec(:W),
            JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()),
        )
        ctx = JCGERuntime.KernelContext()
        for block in blocks
            JCGECore.build!(block, ctx, spec)
        end
        return ctx
    end

    stock = single_region_inventory_context(JCGEBlocks.inventory_treatment(:stock_change))
    stock_sales = only(filter(eq -> eq.tag == :sales, stock.equations))
    stock_cet = only(filter(eq -> eq.tag == :cet, stock.equations))
    stock_nontraded = only(filter(eq -> eq.tag == :xxdsn, stock.equations))
    stock_market = only(filter(eq -> eq.tag == :equil, stock.equations))
    @test contains_expression_reference(stock_sales.payload.expr, JCGECore.EVar, :dst)
    @test contains_expression_reference(stock_cet.payload.expr, JCGECore.EVar, :dst)
    @test contains_expression_reference(stock_nontraded.payload.expr, JCGECore.EVar, :dst)
    @test !contains_expression_reference(stock_market.payload.expr, JCGECore.EVar, :dst)

    marketed = single_region_inventory_context(JCGEBlocks.inventory_treatment(:marketed_demand))
    marketed_sales = only(filter(eq -> eq.tag == :sales, marketed.equations))
    marketed_cet = only(filter(eq -> eq.tag == :cet, marketed.equations))
    marketed_nontraded = only(filter(eq -> eq.tag == :xxdsn, marketed.equations))
    marketed_market = only(filter(eq -> eq.tag == :equil, marketed.equations))
    @test !contains_expression_reference(marketed_sales.payload.expr, JCGECore.EVar, :dst)
    @test !contains_expression_reference(marketed_cet.payload.expr, JCGECore.EVar, :dst)
    @test !contains_expression_reference(marketed_nontraded.payload.expr, JCGECore.EVar, :dst)
    @test contains_expression_reference(marketed_market.payload.expr, JCGECore.EVar, :dst)
end

@testset "JCGEBlocks closure-condition keys" begin
    params = (positive_lower = 1.0e-8,)
    pool = JCGEBlocks.regional_investment_pool(
        :investment_pool,
        [:r1],
        Dict(:r1 => [:g_r1]);
        params=params,
    )
    market = JCGEBlocks.regional_composite_market_clearing(
        :market,
        [:r1],
        Dict(:r1 => [:g_r1]),
        Dict(:r1 => [:a_r1]);
        params=params,
    )
    @test JCGEBlocks.closure_condition(pool, :investment_pool_clearing) ==
        JCGECore.ClosureCondition(:investment_pool, :investment_pool_clearing)
    @test JCGEBlocks.closure_condition(market, :regional_composite_market, :g_r1, :r1) ==
        JCGECore.ClosureCondition(:market, :regional_composite_market, :g_r1, :r1)
end

@testset "JCGEBlocks.GovernmentBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        tau_d = 0.1,
        tau_z = Dict(:g1 => 0.05, :g2 => 0.05),
        tau_m = Dict(:g1 => 0.02, :g2 => 0.02),
        mu = Dict(:g1 => 0.6, :g2 => 0.4),
        ssg = 0.2,
    )
    block = JCGEBlocks.GovernmentBlock(:gov, Symbol[], Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.GovernmentRegionalBlock" begin
    sets = JCGECore.Sets([:g1_r1], [:a1_r1], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    params = (
        tau_d = 0.1,
        tau_z = Dict(:g1_r1 => 0.05),
        tau_m = Dict(:g1_r1 => 0.02),
        mu = Dict(:g1_r1 => 1.0),
        ssg = 0.2,
        FF = Dict(:lab_r1 => 10.0),
    )
    block = JCGEBlocks.government_regional(:gov_r, [:g1_r1], [:lab_r1], :r1, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.PrivateSavingBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab, :cap], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        ssp = 0.2,
        FF = Dict(:lab => 10.0, :cap => 5.0),
    )
    block = JCGEBlocks.PrivateSavingBlock(:sp, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.PrivateSavingRegionalBlock" begin
    sets = JCGECore.Sets([:g1_r1], [:a1_r1], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    params = (ssp = 0.2, FF = Dict(:lab_r1 => 10.0))
    block = JCGEBlocks.private_saving_regional(:ps_r, [:lab_r1], :r1, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.InvestmentBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        lambda = Dict(:g1 => 0.6, :g2 => 0.4),
        Sf = 1.0,
    )
    block = JCGEBlocks.InvestmentBlock(:inv, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.InvestmentRegionalBlock" begin
    sets = JCGECore.Sets([:g1_r1], [:a1_r1], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    params = (lambda = Dict(:g1_r1 => 1.0), Sf = 1.0)
    block = JCGEBlocks.investment_regional(:inv_r, [:g1_r1], :r1, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ArmingtonCESBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        gamma = Dict(:g1 => 1.0, :g2 => 1.0),
        delta_m = Dict(:g1 => 0.5, :g2 => 0.5),
        delta_d = Dict(:g1 => 0.5, :g2 => 0.5),
        eta = Dict(:g1 => 0.5, :g2 => 0.5),
        tau_m = Dict(:g1 => 0.1, :g2 => 0.1),
    )
    block = JCGEBlocks.ArmingtonCESBlock(:arm, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.TransformationCETBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        theta = Dict(:g1 => 1.0, :g2 => 1.0),
        xie = Dict(:g1 => 0.5, :g2 => 0.5),
        xid = Dict(:g1 => 0.5, :g2 => 0.5),
        phi = Dict(:g1 => 1.5, :g2 => 1.5),
        tau_z = Dict(:g1 => 0.1, :g2 => 0.1),
    )
    block = JCGEBlocks.TransformationCETBlock(:cet, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks CET calibration and price responses" begin
    function cet_context(kind, exponent; scale=2.0, share=0.5,
        export_price=1.0, mode=:marketed_demand, inventory_change=0.0, mcp=false)
        sets = JCGECore.Sets([:g], [:a], [:lab], [:hh])
        mappings = JCGECore.Mappings(Dict(:a => :g))
        inventory = JCGEBlocks.inventory_treatment(mode)
        if kind == :transformation
            params = (theta=Dict(:g => scale), xie=Dict(:g => share),
                xid=Dict(:g => 1 - share), phi=Dict(:g => exponent),
                tau_z=Dict(:g => 0.2))
            block = JCGEBlocks.transformation(:cet, [:g], params)
            variables = (output=:Z_g, exports=:E_g, domestic=:D_g,
                export_price=:pe_g, domestic_price=:pd_g, producer_price=:pz_g)
        elseif kind == :cet_xxd_e
            params = (at=Dict(:g => scale), gamma=Dict(:g => share),
                rhot=Dict(:g => exponent), traded=[:g], mcp=mcp)
            block = JCGEBlocks.cet_xxd_e(:cet, [:g], params; inventory)
            variables = (output=:xd_g, exports=:e_g, domestic=:xxd_g,
                export_price=:pe_g, domestic_price=:pd_g, producer_price=:px_g)
        else
            routes = [JCGEBlocks.trade_route(:export, :g, :r, :ROW),
                JCGEBlocks.trade_route(:home, :g, :r, :r)]
            params = (
                cet_scale=Dict((:g, :r) => scale),
                cet_share=Dict(:export => share, :home => 1 - share),
                cet_exponent=Dict((:g, :r) => exponent),
                output_tax=Dict((:g, :r) => 0.2),
                armington_scale=Dict((:g, :r) => 1.0),
                armington_share=Dict(:home => 1.0),
                armington_exponent=Dict((:g, :r) => 0.5),
                world_price=Dict(:export => export_price),
                delivery_wedge=Dict(:export => 1.0, :home => 1.0),
                inventory_change=Dict(:g => inventory_change),
                positive_lower=1.0e-8,
            )
            block = JCGEBlocks.multiregion_trade(:cet, [:r], routes,
                Dict((:g, :r) => :g); inventory, params)
            variables = (output=:Z_g, exports=:T_export, domestic=:T_home,
                export_price=:pS_export, domestic_price=:pS_home, producer_price=:pz_g)
        end
        spec = JCGECore.RunSpec("CETTest", JCGECore.ModelSpec(Any[block], sets, mappings),
            JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
        ctx = JCGERuntime.KernelContext(model=JuMP.Model())
        JCGECore.build!(block, ctx, spec)
        for variable in values(ctx.variables)
            JuMP.set_start_value(variable, 1.0)
        end
        JuMP.set_start_value(ctx.variables[variables.exports], 5.0)
        JuMP.set_start_value(ctx.variables[variables.domestic], 5.0)
        JCGERuntime.compile_equations!(ctx; compile_objective=false)
        return (; ctx, variables, params, kind, exponent, inventory_change, mode)
    end

    function solve_cet(kind, exponent; domestic_quantity=5.0, kwargs...)
        case = cet_context(kind, exponent; kwargs...)
        (; ctx, variables) = case
        JuMP.set_optimizer(ctx.model, JuMP.optimizer_with_attributes(Ipopt.Optimizer,
            "print_level" => 0, "sb" => "yes", "tol" => 1.0e-10))
        gross_output = 10.0 + (kind != :transformation && case.mode == :stock_change ?
            case.inventory_change : 0.0)
        JuMP.fix(ctx.variables[variables.output], gross_output; force=true)
        if kind == :multiregion_trade
            if !isone(exponent)
                JuMP.fix(ctx.variables[:pq_g], 1.0; force=true)
            end
        else
            price = get(kwargs, :export_price, 1.0)
            JuMP.fix(ctx.variables[variables.export_price], price; force=true)
            if !isone(exponent)
                JuMP.fix(ctx.variables[variables.domestic_price], 1.0; force=true)
            end
            kind == :cet_xxd_e && JuMP.fix(ctx.variables[:px_g], 1.0; force=true)
        end
        if haskey(ctx.variables, :dst_g)
            JuMP.fix(ctx.variables[:dst_g], case.inventory_change; force=true)
        end
        if isone(exponent)
            # A separate demand condition selects an allocation at the common
            # marginal revenue; the linear CET does not fix destination shares.
            JuMP.fix(ctx.variables[variables.domestic], domestic_quantity; force=true)
        end
        JuMP.@objective(ctx.model, Min, 0.0)
        JuMP.optimize!(ctx.model)
        @test JuMP.termination_status(ctx.model) in (JuMP.MOI.OPTIMAL, JuMP.MOI.LOCALLY_SOLVED)
        @test JuMP.primal_status(ctx.model) == JuMP.MOI.FEASIBLE_POINT
        violations = JuMP.primal_feasibility_report(ctx.model; atol=0.0)
        @test maximum(values(violations); init=0.0) <= 1.0e-7
        JCGERuntime.evaluate_residuals!(ctx)
        @test maximum(abs(eq.payload.residual) for eq in ctx.equations) <= 1.0e-7
        return (; case..., exports=JuMP.value(ctx.variables[variables.exports]),
            domestic=JuMP.value(ctx.variables[variables.domestic]))
    end

    kinds = (:transformation, :cet_xxd_e, :multiregion_trade)
    for kind in kinds
        @testset "$(kind)" begin
            baseline = solve_cet(kind, 1.5)
            @test isapprox(baseline.exports, 5.0; atol=1.0e-7)
            @test isapprox(baseline.domestic, 5.0; atol=1.0e-7)
            if kind != :cet_xxd_e
                @test isapprox(JuMP.value(baseline.ctx.variables[baseline.variables.producer_price]),
                    1 / 1.2; atol=1.0e-7)
            end
            higher_price = solve_cet(kind, 1.5; export_price=1.1)
            @test higher_price.exports > baseline.exports
            @test higher_price.domestic < baseline.domestic
            @test isapprox(higher_price.exports / higher_price.domestic, 1.1^2; atol=1.0e-7)
            more_elastic = solve_cet(kind, 1.25; export_price=1.1)
            @test isapprox(more_elastic.exports / more_elastic.domestic, 1.1^4; atol=1.0e-7)

            for domestic_quantity in (3.0, 7.0)
                linear = solve_cet(kind, 1.0; domestic_quantity)
                @test isapprox(linear.exports, 10.0 - domestic_quantity; atol=1.0e-7)
                @test isapprox(JuMP.value(linear.ctx.variables[linear.variables.domestic_price]),
                    1.0; atol=1.0e-7)
            end
            weighted = solve_cet(kind, 1.0; share=0.6, export_price=1.2)
            @test isapprox(JuMP.value(weighted.ctx.variables[weighted.variables.domestic_price]),
                0.8; atol=1.0e-7)
            for exponent in (-Inf, -1.0, 0.0, 0.5, Inf, NaN)
                @test_throws ArgumentError cet_context(kind, exponent)
            end
            for scale in (0.0, -1.0, Inf, NaN)
                @test_throws ArgumentError cet_context(kind, 1.5; scale)
            end
            for share in (0.0, 1.0, NaN)
                @test_throws ArgumentError cet_context(kind, 1.5; share)
            end
        end
    end

    for kind in (:cet_xxd_e, :multiregion_trade), exponent in (1.0, 1.5)
        stocked = solve_cet(kind, exponent; mode=:stock_change, inventory_change=2.0)
        @test isapprox(stocked.exports + stocked.domestic, 10.0; atol=1.0e-7)
    end
    for exponent in (1.0, 1.5)
        mcp = cet_context(:cet_xxd_e, exponent; mcp=true)
        @test all(eq -> haskey(eq.payload, :mcp_var), mcp.ctx.equations)
        @test all(eq -> JuMP.constraint_object(eq.payload.constraint).set isa JuMP.MOI.Complements,
            mcp.ctx.equations)
    end
end

@testset "JCGEBlocks.ClosureBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        fixed = Dict(:epsilon => 1.0),
        equalities = [(Symbol(:pz_g1), Symbol(:pq_g1))],
    )
    block = JCGEBlocks.ClosureBlock(:closure, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.UtilityBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (alpha = Dict((:g1, :hh1) => 0.6, (:g2, :hh1) => 0.4),)
    block = JCGEBlocks.UtilityBlock(:util, [:hh1], [:g1, :g2], :cd, :Xp, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.UtilityCDBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (alpha = Dict(:g1 => 0.6, :g2 => 0.4),)
    block = JCGEBlocks.UtilityBlock(:util_cd, Symbol[], Symbol[], :cd, :X, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.UtilityCDXpBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (alpha = Dict(:g1 => 0.6, :g2 => 0.4),)
    block = JCGEBlocks.UtilityBlock(:util_xp, Symbol[], Symbol[], :cd, :Xp, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.UtilityCDRegionalBlock" begin
    sets = JCGECore.Sets([:g1_r1, :g1_r2], [:a1_r1], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    params = (alpha = Dict(:g1_r1 => 1.0, :g1_r2 => 1.0),)
    goods_by_region = Dict(:r1 => [:g1_r1], :r2 => [:g1_r2])
    block = JCGEBlocks.utility_regional(:util_r, goods_by_region, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ExternalBalanceBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        pWe = Dict(:g1 => 1.0, :g2 => 1.0),
        pWm = Dict(:g1 => 1.0, :g2 => 1.0),
        Sf = 1.0,
    )
    block = JCGEBlocks.ExternalBalanceBlock(:bop, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ExternalBalanceVarPriceBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (Sf = 1.0,)
    block = JCGEBlocks.ExternalBalanceVarPriceBlock(:bop_var, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.ForeignTradeBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        E0 = Dict(:g1 => 1.0, :g2 => 2.0),
        M0 = Dict(:g1 => 1.0, :g2 => 2.0),
        pWe0 = Dict(:g1 => 1.0, :g2 => 1.0),
        pWm0 = Dict(:g1 => 1.0, :g2 => 1.0),
        sigma = Dict(:g1 => 2.0, :g2 => 2.0),
        psi = Dict(:g1 => 2.0, :g2 => 2.0),
    )
    block = JCGEBlocks.ForeignTradeBlock(:foreign, Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.PriceAggregationBlock" begin
    sets = JCGECore.Sets([:g1, :g2], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        ay = Dict(:a1 => 1.0),
        ax = Dict((:g1, :a1) => 0.0, (:g2, :a1) => 0.0),
    )
    block = JCGEBlocks.PriceAggregationBlock(:price_agg, Symbol[], Symbol[], params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.InternationalMarketBlock" begin
    sets = JCGECore.Sets([:g1_r1, :g1_r2], [:a1_r1, :a1_r2], [:lab_r1], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1_r1 => :g1_r1))
    mapping = Dict{Tuple{Symbol,Symbol},Symbol}((:g1, :r1) => :g1_r1, (:g1, :r2) => :g1_r2)
    block = JCGEBlocks.international_market(:world, [:g1], [:r1, :r2], mapping)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks.InitialValuesBlock" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        start = Dict(:X_g1 => 1.0),
        lower = Dict(:X_g1 => 0.01),
    )
    block = JCGEBlocks.InitialValuesBlock(:init, params)
    ms = JCGECore.ModelSpec(Any[block], sets, mappings)
    spec = JCGECore.RunSpec("BlocksTest", ms, JCGECore.ClosureSpec(:W), JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext()
    JCGECore.build!(block, ctx, spec)
    @test !isempty(ctx.variables)
    @test !isempty(ctx.equations)
end

@testset "JCGEBlocks auxiliary quantities" begin
    sets = JCGECore.Sets([:g1], [:a1], [:lab], [:hh1])
    mappings = JCGECore.Mappings(Dict(:a1 => :g1))
    params = (
        coefficient = Dict(
            :linked => 2.0,
            (:converted, :linked) => 0.5,
            (:identity, :linked) => 1.0,
            (:identity, :converted) => -2.0,
        ),
        capacity = Dict(:converted => 3.0),
    )
    initial = JCGEBlocks.InitialValuesBlock(:initial,
        (start=Dict(:driver => 2.0),))
    link = JCGEBlocks.quantity_link(:linked_quantity, [:linked],
        Dict(:linked => :driver); params=(coefficient=params.coefficient,))
    transformation = JCGEBlocks.quantity_transformation(:conversion, [:converted],
        Dict(:converted => [:linked]);
        params=(coefficient=params.coefficient,))
    balance = JCGEBlocks.quantity_balance(:identity, [:identity],
        Dict(:identity => [:linked, :converted]);
        params=(coefficient=params.coefficient,))
    capacity = JCGEBlocks.quantity_capacity(:limit, [:converted];
        params=(capacity=params.capacity,))

    ms = JCGECore.ModelSpec(Any[initial, link, transformation, balance, capacity],
        sets, mappings)
    accounting_check = JCGEBlocks.closure_condition(balance, :quantity_balance, :identity)
    closure = JCGECore.ClosureSpec(:W;
        condition_roles=Dict(accounting_check => :accounting_check))
    spec = JCGECore.RunSpec("AuxiliaryQuantities", ms, closure,
        JCGECore.ScenarioSpec(:baseline, Dict{Symbol,Any}()))
    ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    for block in spec.model.blocks
        JCGECore.build!(block, ctx, spec)
    end
    JuMP.set_start_value(ctx.variables[:q_linked], 4.0)
    JuMP.set_start_value(ctx.variables[:q_converted], 2.0)
    JCGERuntime.compile_equations!(ctx; closure=spec.closure,
        compile_objective=false)

    @test haskey(ctx.variables, :q_linked)
    @test haskey(ctx.variables, :q_converted)
    @test JuMP.lower_bound(ctx.variables[:q_linked]) == 0.0
    @test count(eq -> eq.tag == :quantity_link, ctx.equations) == 1
    @test count(eq -> eq.tag == :quantity_transformation, ctx.equations) == 1
    @test count(eq -> eq.tag == :quantity_balance, ctx.equations) == 1
    @test count(eq -> eq.tag == :quantity_capacity, ctx.equations) == 1
    @test only(filter(eq -> eq.tag == :quantity_balance, ctx.equations)).payload.constraint === nothing
    @test all(eq -> eq.payload.constraint !== nothing,
        filter(eq -> eq.tag in (:quantity_link, :quantity_transformation, :quantity_capacity),
            ctx.equations))
    @test contains_expression_reference(
        only(filter(eq -> eq.tag == :quantity_link, ctx.equations)).payload.expr,
        JCGECore.EParam, :coefficient)

    empty_ctx = JCGERuntime.KernelContext(model=JuMP.Model())
    @test_throws ErrorException JCGECore.build!(link, empty_ctx, spec)

    @test_throws ErrorException JCGEBlocks.quantity_transformation(:invalid, [:out],
        Dict(:out => Symbol[]); params=(coefficient=Dict(),))
    @test_throws ErrorException JCGEBlocks.quantity_link(:invalid, [:linked],
        Dict(:other => :driver); params=(coefficient=Dict(:linked => 1.0),))
end
