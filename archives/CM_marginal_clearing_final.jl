using JuMP
using HiGHS
using DataFrames
using Plots

gr()

# Reusable market-clearing function
# -----------------------------

function solve_capacity_market(
    active_generators;
    offers::Dict{String, Float64} = offer_price,
    silent::Bool = true,
    )


    model = Model(HiGHS.Optimizer)

    if silent
        set_silent(model)
    end

    @variables(model, begin
        0 <= cleared_capacity[g in active_generators] <= cap_available[g]
        0 <= q_flat <= q_knee
        q_slope >= 0
        Q >= 0
    end)

    
    @constraint(model, tot_q,
        Q == q_flat + q_slope
        )

    @constraint(model, cm_balance,
        Q == sum(accreditation[g] * cleared_capacity[g] for g in active_generators)
        )

    #@constraints(model, begin
    #    Q == q_flat + q_slope
    #    Q == sum(accreditation[g] * cleared_capacity[g] for g in active_generators)
    #end)


    @objective(model, Max,
        p_cap * q_flat
        + p_cap * q_slope
        - 0.5 * slope * q_slope^2
        - sum(offers[g] * cleared_capacity[g] for g in active_generators)
    )

    optimize!(model)

    cleared_Q = value(Q)

    capacity_price =
        if cleared_Q <= q_knee + 1e-6
            p_cap
        else
            p_cap - slope * value(q_slope)
        end

    capacity_price_alt = -dual(cm_balance)

    marg_pmt_nameplate = Dict(
        g => capacity_price * accreditation[g]
        for g in active_generators
        )


    results = DataFrame(
        Generator = active_generators,
        Nameplate_Cleared_MW = [value(cleared_capacity[g]) for g in active_generators],
        Accreditation = [accreditation[g] for g in active_generators],
        Accredited_Cleared_MW = [
            accreditation[g] * value(cleared_capacity[g]) for g in active_generators
        ],
        Offer_Price = [offers[g] for g in active_generators],
        Offer_Cost = [
            offers[g] * value(cleared_capacity[g]) for g in active_generators
        ],
        Marginal_payment_on_nameplate = [
            (capacity_price * accreditation[g]) for g in active_generators
            ]
    )

    return (
        model = model,
        welfare = objective_value(model),
        cleared_Q = cleared_Q,
        q_flat = value(q_flat),
        q_slope = value(q_slope),
        capacity_price = capacity_price,
        capacity_price_alt = capacity_price_alt,
        marg_pmt_nameplate,
        results = results,
    )
end

# -----------------------------
# Strategic offer module
# -----------------------------

function strategic_offer_search(
    strategic_generator::String;
    bid_min::Float64 = 0.0,
    bid_max::Float64 = 300.0,
    bid_step::Float64 = 1.0,
    true_cost::Float64 = offer_price[strategic_generator],
    )

    strategic_results = DataFrame(
        Strategic_Generator = String[],
        Bid_Offer = Float64[],
        Cleared_Nameplate_MW = Float64[],
        Cleared_Accredited_MW = Float64[],
        Market_Cleared_Q = Float64[],
        Market_Price_Accredited = Float64[],
        Payment_per_Nameplate_MW = Float64[],
        Gross_Revenue = Float64[],
        True_Cost = Float64[],
        Net_Revenue = Float64[],
        Welfare = Float64[],
    )

    for bid in bid_min:bid_step:bid_max

        offers_test = copy(offer_price)
        offers_test[strategic_generator] = bid

        market_test = solve_capacity_market(
            generators;
            offers = offers_test,
            silent = true,
        )

        row = market_test.results[
            market_test.results.Generator .== strategic_generator,
            :
        ]

        cleared_nameplate = row.Nameplate_Cleared_MW[1]
        cleared_accredited = row.Accredited_Cleared_MW[1]

        market_price = market_test.capacity_price

        payment_per_nameplate =
            market_price * accreditation[strategic_generator]

        gross_revenue =
            payment_per_nameplate * cleared_nameplate

        true_cost_total =
            true_cost * cleared_nameplate

        net_revenue =
            gross_revenue - true_cost_total

        push!(
            strategic_results,
            (
                strategic_generator,
                bid,
                cleared_nameplate,
                cleared_accredited,
                market_test.cleared_Q,
                market_price,
                payment_per_nameplate,
                gross_revenue,
                true_cost_total,
                net_revenue,
                market_test.welfare,
            )
        )
    end

    sort!(strategic_results, :Net_Revenue, rev = true)

    best_strategy = strategic_results[1, :]

    return (
        results = strategic_results,
        best_strategy = best_strategy,
    )
end



# -----------------------------
# Generator data
# -----------------------------

# Generators bidding into the capacity auction
generators = ["Gas_CT", "Gas_CC", "Battery", "Demand_Response"]

# Capacity-Nameplate of each resource available
## Units: MW
cap_available = Dict(
    "Gas_CC" => 600.0,
    "Gas_CT" => 500.0,
    "Battery" => 400.0,
    "Demand_Response" => 200.0,
)

# Offer-price for each resource bidding into the capacity auction
## Units: $/MW-yr
offer_price = Dict(
    "Gas_CC" => 75.0,
    "Gas_CT" => 100.0,
    "Battery" => 100.0,
    "Demand_Response" => 150.0,
)

# Resource accreditation for each resource bidding into the capacity auction
## Units: [x], ELCC or equivalent
accreditation = Dict(
    "Gas_CC" => 0.80,
    "Gas_CT" => 0.90,
    "Battery" => 0.70,
    "Demand_Response" => 0.50,
)

print("Resource selections and assumptions")


# -----------------------------
# Demand curve parameters
# -----------------------------
# Capacity at Max. Price
p_cap = 250.0                 ## Maximum price payable, units: $000s/MW-year
q_knee = 900.0                ## Demand at maximum price, units: MW

# Target capacity 
target_capacity = 1500.0      ## Target capacity, units: MW
price_at_target = 100.0       ## Willingness-to-Pay at target capacity, units: $000s/MW-year

slope = (p_cap - price_at_target) / (target_capacity - q_knee)

market = solve_capacity_market(generators; silent = true)
market.results

using DataFrames
using Markdown
using Plots

# -----------------------------
# Generator colors by technology
# -----------------------------
generator_colors = Dict(
    "Gas_CT" => :steelblue,
    "Gas_CC" => :darkorange,
    "Battery" => :seagreen,
    "Demand_Response" => :purple,
)

# Map asset name → technology
function resource_type(g::String)
    if startswith(g, "Gas_CT")
        return "Gas_CT"
    elseif startswith(g, "Gas_CC")
        return "Gas_CC"
    elseif startswith(g, "Battery")
        return "Battery"
    elseif startswith(g, "Demand_Response")
        return "Demand_Response"
    else
        error("Unknown resource type for generator: $g")
    end
end

# -----------------------------
# Marginal pricing summary table
# -----------------------------
summary_df = DataFrame(
    Metric = [
        "Status",
        "Total cleared capacity",
        "Capacity on flat segment",
        "Capacity on sloped segment",
        "Marginal clearing price",
        "Dual price check",
        "Total welfare"
    ],
    Value = Any[
        string(termination_status(market.model)),
        round(market.cleared_Q, digits=2),
        round(market.q_flat, digits=2),
        round(market.q_slope, digits=2),
        round(market.capacity_price, digits=2),
        round(market.capacity_price_alt, digits=2),
        round(market.welfare, digits=2)
    ],
    Unit = [
        "",
        "accredited MW",
        "accredited MW",
        "accredited MW",
        "\$/kW-year",
        "\$/kW-year",
        "\$000s"
    ]
)

md"""
## Pay-as-clear / Marginal Pricing Results

The table below reports the main clearing outcomes under the pay-as-clear mechanism.
"""

display(summary_df)

# -----------------------------
# Marginal price graph
# -----------------------------
q_max = q_knee + p_cap / slope

x_flat = [0.0, q_knee]
y_flat = [p_cap, p_cap]

p_marginal = plot(
    x_flat,
    y_flat,
    linewidth = 3,
    label = "Demand curve",
    xlabel = "Accredited capacity (MW)",
    ylabel = "Capacity price (\$/kW-year)",
    title = "Capacity Market Clearing",
    xlims = (0, q_max * 1.05),
    ylims = (0, p_cap * 1.2),
    color = :blue,
)

x_slope = range(q_knee, q_max, length = 200)
y_slope = [p_cap - slope * (x - q_knee) for x in x_slope]

plot!(
    p_marginal,
    x_slope,
    y_slope,
    linewidth = 3,
    label = "",
    color = :blue,
)

# -----------------------------
# Accredited supply curve
# -----------------------------
supply_df = DataFrame(
    Generator = generators,
    Nameplate_Capacity = [cap_available[g] for g in generators],
    Accreditation = [accreditation[g] for g in generators],
    Accredited_Capacity = [
        accreditation[g] * cap_available[g] for g in generators
    ],
    Offer = [offer_price[g] for g in generators],
    Accredited_Offer = [
        offer_price[g] / accreditation[g] for g in generators
    ],
)

sort!(supply_df, :Accredited_Offer)

cum_cap = 0.0

for i in 1:nrow(supply_df)

    cap_i = supply_df.Accredited_Capacity[i]
    price_i = supply_df.Accredited_Offer[i]
    gen_i = supply_df.Generator[i]
    tech_i = resource_type(gen_i)
    
    plot!(
        p_marginal,
        [cum_cap, cum_cap + cap_i],
        [price_i, price_i],
        linewidth = 3,
        color = generator_colors[tech_i],
        label = gen_i,
    )
    
    cum_cap += cap_i
end

# -----------------------------
# Clearing point
# -----------------------------
scatter!(
    p_marginal,
    [market.cleared_Q],
    [market.capacity_price],
    label = "Marginal clearing point",
    markersize = 6,
    color = :black,
)

vline!(
    p_marginal,
    [market.cleared_Q],
    label = "Cleared capacity",
    linestyle = :dash,
    color = :black,
)

hline!(
    p_marginal,
    [market.capacity_price],
    label = "Marginal price",
    linestyle = :dash,
    color = :gray,
    legend = :topright,
)

display(p_marginal)

## Marginal clearing - strategic rebidding

strategic_asset = "Battery_3"

battery_strategy = strategic_offer_search(
    strategic_asset;
    bid_min = 0.0,
    bid_max = 300.0,
    bid_step = 1.0,
    true_cost = offer_price[strategic_asset],
)

# -----------------------------
# Strategic offer prices
# -----------------------------
best_battery_offer = battery_strategy.best_strategy.Bid_Offer

strategic_offer_price = copy(offer_price)
strategic_offer_price[strategic_asset] = best_battery_offer

strategic_market = solve_capacity_market(
    generators;
    offers = strategic_offer_price,
    silent = true,
)

# -----------------------------
# Plot demand curve with strategic Battery offer
# -----------------------------
q_max = q_knee + p_cap / slope

x_flat = [0.0, q_knee]
y_flat = [p_cap, p_cap]

p_marginal_strategic = plot(
    x_flat,
    y_flat,
    linewidth = 3,
    label = "Demand curve",
    xlabel = "Accredited capacity (MW)",
    ylabel = "Capacity price (\$/kW-year)",
    title = "Capacity Market Clearing with Strategic Battery Offer",
    xlims = (0, q_max * 1.05),
    ylims = (0, p_cap * 1.2),
    color = :black,
)

x_slope = range(q_knee, q_max, length = 200)
y_slope = [p_cap - slope * (x - q_knee) for x in x_slope]

plot!(
    p_marginal_strategic,
    x_slope,
    y_slope,
    linewidth = 3,
    label = :none,
    color = :black,
)

# -----------------------------
# Original supply curve
# -----------------------------
supply_df = DataFrame(
    Generator = generators,
    Nameplate_Capacity = [cap_available[g] for g in generators],
    Accreditation = [accreditation[g] for g in generators],
    Accredited_Capacity = [
        accreditation[g] * cap_available[g] for g in generators
    ],
    Offer = [offer_price[g] for g in generators],
    Accredited_Offer = [
        offer_price[g] / accreditation[g] for g in generators
    ],
)

sort!(supply_df, :Accredited_Offer)

cum_cap = 0.0

for i in 1:nrow(supply_df)

    cap_i = supply_df.Accredited_Capacity[i]
    price_i = supply_df.Accredited_Offer[i]

    plot!(
        p_marginal_strategic,
        [cum_cap, cum_cap + cap_i],
        [price_i, price_i],
        linewidth = 2.5,
        color = :steelblue,
        alpha = 0.55,
        label = i == 1 ? "Original supply" : "",
    )

    cum_cap += cap_i
end

# -----------------------------
# Strategic supply curve
# -----------------------------
strategic_supply_df = DataFrame(
    Generator = generators,
    Nameplate_Capacity = [cap_available[g] for g in generators],
    Accreditation = [accreditation[g] for g in generators],
    Accredited_Capacity = [
        accreditation[g] * cap_available[g] for g in generators
    ],
    Offer = [strategic_offer_price[g] for g in generators],
    Accredited_Offer = [
        strategic_offer_price[g] / accreditation[g] for g in generators
    ],
)

sort!(strategic_supply_df, :Accredited_Offer)

cum_cap = 0.0

for i in 1:nrow(strategic_supply_df)

    cap_i = strategic_supply_df.Accredited_Capacity[i]
    price_i = strategic_supply_df.Accredited_Offer[i]
    g = strategic_supply_df.Generator[i]

    plot!(
        p_marginal_strategic,
        [cum_cap, cum_cap + cap_i],
        [price_i, price_i],
        linewidth = g == strategic_asset ? 4 : 2.5,
        linestyle = :dash,
        color = g == strategic_asset ? :darkred : :gray,
        label = g == strategic_asset ? "Strategic $(strategic_asset) offer" :
                i == 1 ? "Strategic supply" : "",
    )

    cum_cap += cap_i
end

# -----------------------------
# Original clearing point
# -----------------------------
scatter!(
    p_marginal_strategic,
    [market.cleared_Q],
    [market.capacity_price],
    label = "Original clearing point",
    markersize = 6,
    color = :black,
)

vline!(
    p_marginal_strategic,
    [market.cleared_Q],
    label = "",
    linestyle = :dash,
    color = :black,
)

hline!(
    p_marginal_strategic,
    [market.capacity_price],
    label = "Original clearing price",
    linestyle = :dash,
    color = :black,
)

# -----------------------------
# Strategic clearing point
# -----------------------------
scatter!(
    p_marginal_strategic,
    [strategic_market.cleared_Q],
    [strategic_market.capacity_price],
    label = "Strategic clearing point",
    markersize = 7,
    color = :red,
)

vline!(
    p_marginal_strategic,
    [strategic_market.cleared_Q],
    label = "",
    linestyle = :dot,
    color = :red,
)

hline!(
    p_marginal_strategic,
    [strategic_market.capacity_price],
    label = "Strategic clearing price",
    linestyle = :dot,
    color = :red,
    legend = :topright,
)

# -----------------------------
# Annotation: strategic rebid
# -----------------------------
original_battery_offer = offer_price[strategic_asset]

const ANNOTATION_SIZE = 10
const ANNOTATION_COLOR = :black

annotation_text =
    "Strategic rebid: $(strategic_asset) \$$(round(original_battery_offer, digits=0)) → " *
    "\$$(round(best_battery_offer, digits=0)) /kW-yr"

annotation_style(str) = text(
    str,
    ANNOTATION_SIZE,
    ANNOTATION_COLOR,
    :left,
)

p_annotation = plot(
    [0], [0],
    seriestype = :scatter,
    markersize = 0,
    xlims = (0, 1),
    ylims = (0, 1),
    axis = nothing,
    grid = false,
    background_color = :white,
    legend = :none,
    fontfamily = "Computer Modern",
)

annotate!(
    p_annotation,
    0.02, 0.5,
    annotation_style(annotation_text),
)

# -----------------------------
# Combine plots
# -----------------------------
p_final = plot(
    p_marginal_strategic,
    p_annotation,
    layout = @layout([a; b{0.15h}]),
)

display(p_final)

# -----------------------------
# Summary table: strategic case
# -----------------------------
strategic_summary_df = DataFrame(
    Metric = [
        "Status",
        "Total cleared capacity",
        "Marginal clearing price",
        "Battery offer original",
        "Battery offer strategic",
        "Total welfare"
    ],
    Value = Any[
        string(termination_status(strategic_market.model)),
        round(strategic_market.cleared_Q, digits=2),
        round(strategic_market.capacity_price, digits=2),
        round(original_battery_offer, digits=2),
        round(best_battery_offer, digits=2),
        round(strategic_market.welfare, digits=2)
    ],
    Unit = [
        "",
        "accredited MW",
        "\$/kW-year",
        "\$/kW-year",
        "\$/kW-year",
        "\$000s"
    ]
)

display(strategic_summary_df)

## Overlay pay-as-bid rebid offers
# Rebuild marginal graph; only show rebids in legend

# -----------------------------
# Helper: map asset name to resource type
# -----------------------------
function resource_type(g::String)
    if startswith(g, "Gas_CT")
        return "Gas_CT"
    elseif startswith(g, "Gas_CC")
        return "Gas_CC"
    elseif startswith(g, "Battery")
        return "Battery"
    elseif startswith(g, "Demand_Response")
        return "Demand_Response"
    else
        error("Unknown resource type for generator: $g")
    end
end

# -----------------------------
# Generator colors by technology
# -----------------------------
generator_colors = Dict(
    "Gas_CT" => :steelblue,
    "Gas_CC" => :darkorange,
    "Battery" => :seagreen,
    "Demand_Response" => :purple,
)

q_max = q_knee + p_cap / slope

x_flat = [0.0, q_knee]
y_flat = [p_cap, p_cap]

p_pay_as_bid = plot(
    x_flat,
    y_flat,
    linewidth = 3,
    label = "",
    xlabel = "Accredited capacity (MW)",
    ylabel = "Capacity price (\$/kW-year)",
    title = "Pay-as-Bid Rebid Offers Relative to Marginal Clearing",
    xlims = (0, q_max * 1.05),
    ylims = (0, p_cap * 1.2),
    color = :blue,
)

x_slope = range(q_knee, q_max, length = 200)
y_slope = [p_cap - slope * (x - q_knee) for x in x_slope]

plot!(
    p_pay_as_bid,
    x_slope,
    y_slope,
    linewidth = 3,
    label = "",
    color = :blue,
)

# -----------------------------
# Original accredited supply curve
# hidden from legend
# -----------------------------
cum_cap = 0.0

for i in 1:nrow(supply_df)

    g = supply_df.Generator[i]
    tech = resource_type(g)

    cap_i = supply_df.Accredited_Capacity[i]
    price_i = supply_df.Accredited_Offer[i]

    plot!(
        p_pay_as_bid,
        [cum_cap, cum_cap + cap_i],
        [price_i, price_i],
        linewidth = 3,
        color = generator_colors[tech],
        label = "",
    )

    cum_cap += cap_i
end

# -----------------------------
# Original clearing point
# hidden from legend
# -----------------------------
scatter!(
    p_pay_as_bid,
    [market.cleared_Q],
    [market.capacity_price],
    label = "",
    markersize = 6,
    color = :black,
)

vline!(
    p_pay_as_bid,
    [market.cleared_Q],
    label = "",
    linestyle = :dash,
    color = :black,
)

hline!(
    p_pay_as_bid,
    [market.capacity_price],
    label = "",
    linestyle = :dash,
    color = :gray,
)

# -----------------------------
# Pay-as-bid rebid offers
# -----------------------------
pay_as_bid_offer = Dict(
    g => market.capacity_price * accreditation[g]
    for g in generators
)

pay_as_bid_supply_df = copy(supply_df)

pay_as_bid_supply_df.Pay_As_Bid_Offer_Nameplate = [
    pay_as_bid_offer[g] for g in pay_as_bid_supply_df.Generator
]

pay_as_bid_supply_df.Pay_As_Bid_Offer_Accredited = [
    pay_as_bid_offer[g] / accreditation[g] for g in pay_as_bid_supply_df.Generator
]

cum_cap = 0.0

for i in 1:nrow(pay_as_bid_supply_df)

    g = pay_as_bid_supply_df.Generator[i]
    tech = resource_type(g)

    cap_i = pay_as_bid_supply_df.Accredited_Capacity[i]
    price_i = pay_as_bid_supply_df.Pay_As_Bid_Offer_Accredited[i]

    plot!(
        p_pay_as_bid,
        [cum_cap, cum_cap + cap_i],
        [price_i, price_i],
        linewidth = 4,
        linestyle = :dash,
        color = generator_colors[tech],
        label = "$(g) rebid",
    )

    cum_cap += cap_i
end

plot!(p_pay_as_bid, legend = :topright)

display(p_pay_as_bid)


vcg_results = DataFrame(
    Generator = String[],
    Nameplate_Cleared_MW = Float64[],
    Accredited_Cleared_MW = Float64[],
    Offer_Cost = Float64[],
    Welfare_All = Float64[],
    Welfare_Without_Generator = Float64[],
    VCG_Payment = Float64[],
    VCG_Price_per_Nameplate_MW = Float64[],
    VCG_Price_per_Accredited_MW = Float64[],
    Marginal_pmt_nameplate = Float64[],
)

for g in generators

    row = market.results[market.results.Generator .== g, :]

    cleared_nameplate = row.Nameplate_Cleared_MW[1]
    cleared_accredited = row.Accredited_Cleared_MW[1]
    offer_cost_g = row.Offer_Cost[1]
    
    market_welfare = market.welfare
    market_welfare_adj = market_welfare + offer_cost_g
   

    if cleared_nameplate > 1e-6

        active_without_g = [h for h in generators if h != g]
        market_without_g = solve_capacity_market(active_without_g) 

        welfare_without_g = market_without_g.welfare

        vcg_payment = welfare_without_g - market_welfare_adj

        vcg_price_nameplate = -vcg_payment / cleared_nameplate
        vcg_price_accredited = -vcg_payment / cleared_accredited
        marg_pmt_nameplate = market.marg_pmt_nameplate[g]
    else
        welfare_without_g = market.welfare
        vcg_payment = 0.0
        vcg_price_nameplate = 0.0
        vcg_price_accredited = 0.0
        marg_pmt_nameplate = 0.0
    end

    push!(
        vcg_results,
        (
            g,
            cleared_nameplate,
            cleared_accredited,
            offer_cost_g,
            market.welfare,
            welfare_without_g,
            vcg_payment,
            vcg_price_nameplate,
            vcg_price_accredited,
            marg_pmt_nameplate,
        )
    )
end

#println("\nVCG Results:")
#println(vcg_results)


default(
    fontfamily = "Computer Modern",
    linewidth = 2,
    grid = true,
    gridalpha = 0.2,
    framestyle = :box,
    legendfontsize = 8,
    guidefontsize = 9,
    tickfontsize = 8,
    titlefontsize = 10,
    size = (700, 450),
)
## Optional: VCG payment comparison plot - Accredited
# -----------------------------

    p_vcg = bar(
        vcg_results.Generator,
        vcg_results.VCG_Price_per_Accredited_MW,
        label = "VCG price per accredited MW",
        xlabel = "Resource",
        ylabel = "\$/accredited-MW-year",
        title = "VCG Prices by Resource against Pay-as-Clear Price - Accredited Basis",
        legend = :topright,
    )

    hline!(
        p_vcg,
        [market.capacity_price],
        label = "Marginal clearing price",
        linestyle = :dash,
        color = :black,
    )

    display(p_vcg)

## Optional: VCG payment comparison plot - Nameplate
# -----------------------------

    p_vcg_nameplate = bar(
        vcg_results.Generator,
        vcg_results.VCG_Price_per_Nameplate_MW,
        label = "VCG price per nameplate MW",
        xlabel = "Resource",
        ylabel = "\$/nameplate-MW-year",
        title = "VCG Prices by Resource against Pay-as-Clear Price - Nameplate",
        legend = :topright,
    )

    plot!(
        vcg_results.Generator,
        vcg_results.Marginal_pmt_nameplate,
        seriestype = :scatter,   # <- key change
        markersize = 6,
        label = "Marginal payment per nameplate MW",
    )

    display(p_vcg_nameplate)

#

# -----------------------------

