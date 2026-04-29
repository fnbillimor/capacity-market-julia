# market_functions.jl

using JuMP
using HiGHS
using DataFrames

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

function demand_benefit(Q::Real; demand_params)
    p_cap = demand_params.p_cap
    q_knee = demand_params.q_knee
    slope = demand_params.slope

    q_flat = min(float(Q), q_knee)
    q_slope = max(float(Q) - q_knee, 0.0)

    return p_cap * q_flat + p_cap * q_slope - 0.5 * slope * q_slope^2
end

function build_supply_df(
    active_generators;
    cap_available,
    accreditation,
    offers,
)
    supply_df = DataFrame(
        Generator = active_generators,
        Resource_Type = [resource_type(g) for g in active_generators],
        Nameplate_Capacity = [cap_available[g] for g in active_generators],
        Accreditation = [accreditation[g] for g in active_generators],
        Accredited_Capacity = [
            accreditation[g] * cap_available[g] for g in active_generators
        ],
        Offer_Price = [offers[g] for g in active_generators],
        Accredited_Offer = [offers[g] / accreditation[g] for g in active_generators],
    )

    sort!(supply_df, :Accredited_Offer)
    return supply_df
end

function identify_marginal_price_setter(
    market_results::DataFrame;
    capacity_price::Float64,
    tolerance::Float64 = 1e-6,
 )
    cleared = market_results[market_results.Nameplate_Cleared_MW .> tolerance, :]

    if nrow(cleared) == 0
        return missing
    end

    cleared.Price_Distance = abs.(cleared.Accredited_Offer .- capacity_price)
    sort!(cleared, [:Price_Distance, :Accredited_Offer])

    return cleared.Generator[1]
end

function solve_capacity_market(
    active_generators;
    cap_available,
    accreditation,
    offers,
    demand_params,
    silent::Bool = true,
 )
    p_cap = demand_params.p_cap
    q_knee = demand_params.q_knee
    slope = demand_params.slope

    # Use direct_model to avoid Julia 1.12 / MOI bridge world-age issues.
    model = direct_model(HiGHS.Optimizer())

    if silent
        set_silent(model)
    end

    @variables(model, begin
        0 <= cleared_capacity[g in active_generators] <= cap_available[g]
        0 <= q_flat <= q_knee
        0 <= q_short <= q_knee
        q_slope >= 0
        Q >= 0
    end)

    @constraint(model, tot_q, Q == q_flat + q_slope)

    @constraint(model, cm_balance,
        Q + q_short == sum(accreditation[g] * cleared_capacity[g] for g in active_generators)
    )

    @objective(model, Max,
        p_cap * q_flat
        + p_cap * q_slope
        - 0.5 * slope * q_slope^2
        - p_cap * q_short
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

    results = DataFrame(
        Generator = active_generators,
        Resource_Type = [resource_type(g) for g in active_generators],
        Nameplate_Cleared_MW = [value(cleared_capacity[g]) for g in active_generators],
        Accreditation = [accreditation[g] for g in active_generators],
        Accredited_Cleared_MW = [
            accreditation[g] * value(cleared_capacity[g]) for g in active_generators
        ],
        Offer_Price = [offers[g] for g in active_generators],
        Accredited_Offer = [offers[g] / accreditation[g] for g in active_generators],
        Offer_Cost = [offers[g] * value(cleared_capacity[g]) for g in active_generators],
        Pay_As_Clear_Payment_Nameplate = [
            capacity_price * accreditation[g] for g in active_generators
        ],
        Pay_As_Clear_Total_Payment = [
            capacity_price * accreditation[g] * value(cleared_capacity[g])
            for g in active_generators
        ],
    )

    marginal_payment_nameplate = Dict(
        g => capacity_price * accreditation[g]
        for g in active_generators
    )

    marginal_price_setter = identify_marginal_price_setter(
        results;
        capacity_price = capacity_price,
    )

    gross_benefit = demand_benefit(cleared_Q; demand_params = demand_params)

    return (
        model = model,
        results = results,
        welfare = objective_value(model),
        demand_benefit = gross_benefit,
        cleared_Q = cleared_Q,
        q_flat = value(q_flat),
        q_slope = value(q_slope),
        capacity_price = capacity_price,
        capacity_price_alt = capacity_price_alt,
        marginal_payment_nameplate = marginal_payment_nameplate,
        marginal_price_setter = marginal_price_setter,
    )
end
