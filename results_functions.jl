# results_functions.jl

using DataFrames

function market_summary_table(market)
    return DataFrame(
        Metric = [
            "Status",
            "Total cleared capacity",
            "Capacity on flat segment",
            "Capacity on sloped segment",
            "Marginal clearing price",
            "Dual price check",
            "Marginal price setter",
            "Demand benefit",
            "Offer-cost welfare",
        ],
        Value = Any[
            string(termination_status(market.model)),
            round(market.cleared_Q, digits = 2),
            round(market.q_flat, digits = 2),
            round(market.q_slope, digits = 2),
            round(market.capacity_price, digits = 2),
            round(market.capacity_price_alt, digits = 2),
            market.marginal_price_setter,
            round(market.demand_benefit, digits = 2),
            round(market.welfare, digits = 2),
        ],
        Unit = [
            "",
            "accredited MW",
            "accredited MW",
            "accredited MW",
            "000 USD/accredited-MW-year",
            "000 USD/accredited-MW-year",
            "",
            "000 USD",
            "000 USD",
        ],
    )
end

function mechanism_summary_table(;
    base_market,
    pac_strategic_market,
    pab_naive_payments,
    pab_strategic_market,
    pab_strategic_payments,
    vcg_results,
)
    pay_as_clear_resource_payments = sum(base_market.results.Pay_As_Clear_Total_Payment)

    pay_as_clear_strategic_resource_payments =
        sum(pac_strategic_market.results.Pay_As_Clear_Total_Payment)

    pay_as_bid_naive_resource_payments = sum(pab_naive_payments.Total_Payment)

    pay_as_bid_strategic_resource_payments = sum(pab_strategic_payments.Total_Payment)

    vcg_resource_payments = sum(vcg_results.VCG_Payment)

    return DataFrame(
        Mechanism = [
            "Pay-as-clear",
            "Pay-as-clear w/ strategic rebidding by price setter",
            "Pay-as-bid (naive, no strategic)",
            "Pay-as-bid (strategic; all bidders rebid to marginal price)",
            "VCG",
        ],
        Cleared_Accredited_MW = [
            base_market.cleared_Q,
            pac_strategic_market.cleared_Q,
            base_market.cleared_Q,
            pab_strategic_market.cleared_Q,
            base_market.cleared_Q,
        ],
        Demand_Benefit = [
            base_market.demand_benefit,
            pac_strategic_market.demand_benefit,
            base_market.demand_benefit,
            pab_strategic_market.demand_benefit,
            base_market.demand_benefit,
        ],
        Resource_Payments = [
            pay_as_clear_resource_payments,
            pay_as_clear_strategic_resource_payments,
            pay_as_bid_naive_resource_payments,
            pay_as_bid_strategic_resource_payments,
            vcg_resource_payments,
        ],
        Total_System_Value_Benefits_Minus_Payments = [
            base_market.demand_benefit - pay_as_clear_resource_payments,
            pac_strategic_market.demand_benefit - pay_as_clear_strategic_resource_payments,
            base_market.demand_benefit - pay_as_bid_naive_resource_payments,
            pab_strategic_market.demand_benefit - pay_as_bid_strategic_resource_payments,
            base_market.demand_benefit - vcg_resource_payments,
        ],
        Notes = [
            "Uniform clearing price paid per accredited MW.",
            "Base marginal price setter strategically chooses its best pay-as-clear offer.",
            "Accepted resources are paid their submitted nameplate offers.",
            "All bidders rebid to the base marginal accredited price on a nameplate-equivalent basis.",
            "Clarke-pivot payments from externality calculation under truthful offers.",
        ],
    )
end

function round_numeric_columns!(df::DataFrame; digits::Int = 2)
    for c in names(df)
        if eltype(df[!, c]) <: AbstractFloat
            df[!, c] = round.(df[!, c], digits = digits)
        end
    end
    return df
end
