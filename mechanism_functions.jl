# mechanism_functions.jl

using DataFrames

function pay_as_clear_payments(market)
    df = copy(market.results)
    df.Payment_Nameplate = df.Pay_As_Clear_Payment_Nameplate
    df.Total_Payment = df.Pay_As_Clear_Total_Payment
    return df
end

function pay_as_bid_naive_payments(market)
    df = copy(market.results)
    df.Payment_Nameplate = df.Offer_Price
    df.Total_Payment = df.Offer_Price .* df.Nameplate_Cleared_MW
    return df
end

function rebid_all_to_marginal_price(
    active_generators;
    market,
    accreditation,
    )
    return Dict(
        g => market.capacity_price * accreditation[g]
        for g in active_generators
    )
end

function strategic_offer_search(
    strategic_generator::String;
    active_generators,
    cap_available,
    accreditation,
    base_offers,
    demand_params,
    bid_min::Float64 = 0.0,
    bid_max::Float64 = 300.0,
    bid_step::Float64 = 1.0,
    true_cost::Float64 = base_offers[strategic_generator],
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
        Demand_Benefit = Float64[],
        Welfare = Float64[],
    )

    for bid in bid_min:bid_step:bid_max
        offers_test = copy(base_offers)
        offers_test[strategic_generator] = bid

        market_test = solve_capacity_market(
            active_generators;
            cap_available = cap_available,
            accreditation = accreditation,
            offers = offers_test,
            demand_params = demand_params,
            silent = true,
        )

        row = market_test.results[
            market_test.results.Generator .== strategic_generator,
            :
        ]

        cleared_nameplate = row.Nameplate_Cleared_MW[1]
        cleared_accredited = row.Accredited_Cleared_MW[1]
        payment_per_nameplate = market_test.capacity_price * accreditation[strategic_generator]
        gross_revenue = payment_per_nameplate * cleared_nameplate
        true_cost_total = true_cost * cleared_nameplate
        net_revenue = gross_revenue - true_cost_total

        push!(
            strategic_results,
            (
                strategic_generator,
                bid,
                cleared_nameplate,
                cleared_accredited,
                market_test.cleared_Q,
                market_test.capacity_price,
                payment_per_nameplate,
                gross_revenue,
                true_cost_total,
                net_revenue,
                market_test.demand_benefit,
                market_test.welfare,
            )
        )
    end

    sort!(strategic_results, :Net_Revenue, rev = true)

    return (
        results = strategic_results,
        best_strategy = strategic_results[1, :],
    )
end

function solve_pay_as_clear_strategic_by_price_setter(
    base_market;
    active_generators,
    cap_available,
    accreditation,
    base_offers,
    demand_params,
    bid_min::Float64 = 0.0,
    bid_max::Float64 = 300.0,
    bid_step::Float64 = 1.0,
)
    strategic_generator = base_market.marginal_price_setter

    if ismissing(strategic_generator)
        error("Could not identify marginal price setter for strategic rebidding.")
    end

    search = strategic_offer_search(
        strategic_generator;
        active_generators = active_generators,
        cap_available = cap_available,
        accreditation = accreditation,
        base_offers = base_offers,
        demand_params = demand_params,
        bid_min = bid_min,
        bid_max = bid_max,
        bid_step = bid_step,
        true_cost = base_offers[strategic_generator],
    )

    strategic_offers = copy(base_offers)
    strategic_offers[strategic_generator] = search.best_strategy.Bid_Offer

    strategic_market = solve_capacity_market(
        active_generators;
        cap_available = cap_available,
        accreditation = accreditation,
        offers = strategic_offers,
        demand_params = demand_params,
        silent = true,
    )

    return (
        strategic_generator = strategic_generator,
        strategic_offers = strategic_offers,
        strategic_market = strategic_market,
        search = search,
    )
end

function calculate_vcg_results(
    base_market;
    active_generators,
    cap_available,
    accreditation,
    offers,
    demand_params,
)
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
        Pay_As_Clear_Payment_Nameplate = Float64[],
    )

    for g in active_generators
        row = base_market.results[base_market.results.Generator .== g, :]

        cleared_nameplate = row.Nameplate_Cleared_MW[1]
        cleared_accredited = row.Accredited_Cleared_MW[1]
        offer_cost_g = row.Offer_Cost[1]

        market_welfare_excluding_g_cost = base_market.welfare + offer_cost_g

        if cleared_nameplate > 1e-6
            active_without_g = [h for h in active_generators if h != g]

            market_without_g = solve_capacity_market(
                active_without_g;
                cap_available = cap_available,
                accreditation = accreditation,
                offers = offers,
                demand_params = demand_params,
                silent = true,
            )

            welfare_without_g = market_without_g.welfare

            # Clarke pivot payment to the generator.
            # Positive value = payment made to the resource.
            vcg_payment = market_welfare_excluding_g_cost - welfare_without_g

            vcg_price_nameplate = vcg_payment / cleared_nameplate
            vcg_price_accredited = vcg_payment / cleared_accredited
            pay_as_clear_pmt_nameplate = base_market.marginal_payment_nameplate[g]
        else
            welfare_without_g = base_market.welfare
            vcg_payment = 0.0
            vcg_price_nameplate = 0.0
            vcg_price_accredited = 0.0
            pay_as_clear_pmt_nameplate = 0.0
        end

        push!(
            vcg_results,
            (
                g,
                cleared_nameplate,
                cleared_accredited,
                offer_cost_g,
                base_market.welfare,
                welfare_without_g,
                vcg_payment,
                vcg_price_nameplate,
                vcg_price_accredited,
                pay_as_clear_pmt_nameplate,
            )
        )
    end

    return vcg_results
end
