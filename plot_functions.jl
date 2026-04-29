# plot_functions.jl

using DataFrames
using Plots

gr()

function set_plot_defaults!()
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
        size = (800, 500),
    )
end

function add_demand_curve!(p; demand_params, color = :blue, label = "Demand curve")
    p_cap = demand_params.p_cap
    q_knee = demand_params.q_knee
    slope = demand_params.slope
    q_max = q_knee + p_cap / slope

    plot!(p, [0.0, q_knee], [p_cap, p_cap], linewidth = 3, color = color, label = label)

    x_slope = range(q_knee, q_max, length = 200)
    y_slope = [p_cap - slope * (x - q_knee) for x in x_slope]

    plot!(p, x_slope, y_slope, linewidth = 3, color = color, label = "")

    return p
end

function plot_market_clearing(
    market;
    active_generators,
    cap_available,
    accreditation,
    offers,
    demand_params,
    generator_colors,
    title = "Market Clearing",
)
    p_cap = demand_params.p_cap
    q_knee = demand_params.q_knee
    slope = demand_params.slope
    q_max = q_knee + p_cap / slope

    p = plot(
        xlabel = "Accredited capacity (MW)",
        ylabel = "Product price (000 USD/MW-year)",
        title = title,
        xlims = (0, q_max * 1.05),
        ylims = (0, p_cap * 1.2),
    )

    add_demand_curve!(p; demand_params = demand_params)

    supply_df = build_supply_df(
        active_generators;
        cap_available = cap_available,
        accreditation = accreditation,
        offers = offers,
    )

    cum_cap = 0.0

    for i in 1:nrow(supply_df)
        g = supply_df.Generator[i]
        tech = supply_df.Resource_Type[i]
        cap_i = supply_df.Accredited_Capacity[i]
        price_i = supply_df.Accredited_Offer[i]

        plot!(
            p,
            [cum_cap, cum_cap + cap_i],
            [price_i, price_i],
            linewidth = 3,
            color = generator_colors[tech],
            label = g,
        )

        cum_cap += cap_i
    end

    scatter!(p, [market.cleared_Q], [market.capacity_price], label = "Clearing point", markersize = 6, color = :black)
    vline!(p, [market.cleared_Q], label = "Cleared capacity", linestyle = :dash, color = :black)
    hline!(p, [market.capacity_price], label = "Clearing price", linestyle = :dash, color = :gray)

    return p
end

function plot_pay_as_clear_strategic(
    base_market,
    strategic_market;
    active_generators,
    cap_available,
    accreditation,
    base_offers,
    strategic_offers,
    demand_params,
    strategic_generator,
    generator_colors,
)
    p_cap = demand_params.p_cap
    q_knee = demand_params.q_knee
    slope = demand_params.slope
    q_max = q_knee + p_cap / slope

    p = plot(
        xlabel = "Accredited capacity (MW)",
        ylabel = "Product price (000 USD/MW-year)",
        title = "Pay-as-Clear Strategic Rebid by Price Setter",
        xlims = (0, q_max * 1.05),
        ylims = (0, p_cap * 1.2),
    )

    add_demand_curve!(p; demand_params = demand_params, color = :black)

    base_supply = build_supply_df(
        active_generators;
        cap_available = cap_available,
        accreditation = accreditation,
        offers = base_offers,
    )

    cum_cap = 0.0
    for i in 1:nrow(base_supply)
        cap_i = base_supply.Accredited_Capacity[i]
        price_i = base_supply.Accredited_Offer[i]
        plot!(p, [cum_cap, cum_cap + cap_i], [price_i, price_i], linewidth = 2.5, color = :steelblue, alpha = 0.5, label = i == 1 ? "Original supply" : "")
        cum_cap += cap_i
    end

    strategic_supply = build_supply_df(
        active_generators;
        cap_available = cap_available,
        accreditation = accreditation,
        offers = strategic_offers,
    )

    cum_cap = 0.0
    for i in 1:nrow(strategic_supply)
        g = strategic_supply.Generator[i]
        cap_i = strategic_supply.Accredited_Capacity[i]
        price_i = strategic_supply.Accredited_Offer[i]
        plot!(
            p,
            [cum_cap, cum_cap + cap_i],
            [price_i, price_i],
            linewidth = g == strategic_generator ? 4 : 2.5,
            linestyle = :dash,
            color = g == strategic_generator ? :darkred : :gray,
            label = g == strategic_generator ? "Strategic $g offer" : i == 1 ? "Strategic supply" : "",
        )
        cum_cap += cap_i
    end

    scatter!(p, [base_market.cleared_Q], [base_market.capacity_price], label = "Base clearing point", markersize = 6, color = :black)
    scatter!(p, [strategic_market.cleared_Q], [strategic_market.capacity_price], label = "Strategic clearing point", markersize = 7, color = :red)
    hline!(p, [base_market.capacity_price], label = "Base clearing price", linestyle = :dash, color = :black)
    hline!(p, [strategic_market.capacity_price], label = "Strategic clearing price", linestyle = :dot, color = :red)

    return p
end

function plot_pay_as_bid_rebids(
    base_market,
    strategic_market;
    active_generators,
    cap_available,
    accreditation,
    base_offers,
    strategic_offers,
    demand_params,
    generator_colors,
 )
    p_cap = demand_params.p_cap
    q_knee = demand_params.q_knee
    slope = demand_params.slope
    q_max = q_knee + p_cap / slope

    p = plot(
        xlabel = "Accredited capacity (MW)",
        ylabel = "Product price (000 USD/MW-year)",
        title = "Pay-as-Bid Strategic Rebids Relative to Base Clearing",
        xlims = (0, q_max * 1.05),
        ylims = (0, p_cap * 1.2),
    )

    add_demand_curve!(p; demand_params = demand_params, color = :blue, label = "")

    base_supply = build_supply_df(
        active_generators;
        cap_available = cap_available,
        accreditation = accreditation,
        offers = base_offers,
    )

    cum_cap = 0.0
    for i in 1:nrow(base_supply)
        g = base_supply.Generator[i]
        tech = base_supply.Resource_Type[i]
        cap_i = base_supply.Accredited_Capacity[i]
        price_i = base_supply.Accredited_Offer[i]
        plot!(p, [cum_cap, cum_cap + cap_i], [price_i, price_i], linewidth = 2.5, color = generator_colors[tech], alpha = 0.45, label = "")
        cum_cap += cap_i
    end

    strategic_supply = build_supply_df(
        active_generators;
        cap_available = cap_available,
        accreditation = accreditation,
        offers = strategic_offers,
    )

    cum_cap = 0.0
    for i in 1:nrow(strategic_supply)
        g = strategic_supply.Generator[i]
        tech = strategic_supply.Resource_Type[i]
        cap_i = strategic_supply.Accredited_Capacity[i]
        price_i = strategic_supply.Accredited_Offer[i]
        plot!(p, [cum_cap, cum_cap + cap_i], [price_i, price_i], linewidth = 4, linestyle = :dash, color = generator_colors[tech], label = "$g rebid")
        cum_cap += cap_i
    end

    scatter!(p, [base_market.cleared_Q], [base_market.capacity_price], label = "Base clearing point", markersize = 6, color = :black)
    scatter!(p, [strategic_market.cleared_Q], [strategic_market.capacity_price], label = "Strategic PAB clearing point", markersize = 7, color = :red)

    return p
end

function plot_vcg_prices(vcg_results, base_market, strategic_market; basis::Symbol = :accredited)
    if basis == :accredited
        y = vcg_results.VCG_Price_per_Accredited_MW
        ylabel = "VCG price (000 USD/accredited-MW-year)"
        title = "VCG Prices by Resource - Accredited Basis"
        hline_value = base_market.capacity_price
        hline_value_strat = strategic_market.capacity_price
        hline_label = "Pay-as-clear price"
    elseif basis == :nameplate
        y = vcg_results.VCG_Price_per_Nameplate_MW
        ylabel = "VCG price (000 USD/nameplate-MW-year)"
        title = "VCG Prices by Resource - Nameplate Basis"
        hline_value = NaN
        hline_label = ""
    else
        error("basis must be :accredited or :nameplate")
    end

    p = bar(
        vcg_results.Generator,
        y,
        label = "VCG price",
        xlabel = "Resource",
        ylabel = ylabel,
        title = title,
        legend = :topright,
        xrotation = 45,
    )

    if basis == :accredited
        hline!(p, [hline_value], label = "Pay-as-clear (naive)", linestyle = :dash, color = :black)
        hline!(p, [hline_value_strat], label = "Pay-as-clear (strategic)", linestyle = :dash, color = :red)
    else
        plot!(p, vcg_results.Generator, vcg_results.Pay_As_Clear_Payment_Nameplate, seriestype = :scatter, markersize = 5, label = "Pay-as-clear payment/nameplate")
    end

    return p
end
