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
