# main.jl

using DataFrames
using CSV
using Plots

include("inputs_small.jl")
include("market_functions.jl")
include("mechanism_functions.jl")
include("results_functions.jl")
include("plot_functions.jl")

set_plot_defaults!()

mkpath("outputs/tables")
mkpath("outputs/plots")

# -----------------------------
# 1. Base pay-as-clear market
# -----------------------------

base_market = solve_capacity_market(
    GENERATORS;
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    offers = OFFER_PRICE,
    demand_params = DEMAND_PARAMS,
    silent = true,
)

base_market_summary = market_summary_table(base_market)
base_results = base_market.results
base_supply = build_supply_df(
    GENERATORS;
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    offers = OFFER_PRICE,
)

CSV.write("outputs/tables/base_market_summary.csv", base_market_summary)
CSV.write("outputs/tables/base_market_resource_results.csv", base_results)
CSV.write("outputs/tables/base_supply_curve.csv", base_supply)

p_base = plot_market_clearing(
    base_market;
    active_generators = GENERATORS,
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    offers = OFFER_PRICE,
    demand_params = DEMAND_PARAMS,
    generator_colors = GENERATOR_COLORS,
    title = "Pay-as-Clear Capacity Market Clearing",
)

savefig(p_base, "outputs/plots/pay_as_clear_market_clearing.png")
display(p_base)
# -----------------------------
# 2. Pay-as-clear strategic rebidding by marginal price setter
# -----------------------------

pac_strategic = solve_pay_as_clear_strategic_by_price_setter(
    base_market;
    active_generators = GENERATORS,
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    base_offers = OFFER_PRICE,
    demand_params = DEMAND_PARAMS,
    bid_min = 0.0,
    bid_max = 300.0,
    bid_step = 1.0,
)

pac_strategic_market = pac_strategic.strategic_market

CSV.write("outputs/tables/pay_as_clear_strategic_search.csv", pac_strategic.search.results)
CSV.write("outputs/tables/pay_as_clear_strategic_resource_results.csv", pac_strategic_market.results)

p_pac_strategic = plot_pay_as_clear_strategic(
    base_market,
    pac_strategic_market;
    active_generators = GENERATORS,
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    base_offers = OFFER_PRICE,
    strategic_offers = pac_strategic.strategic_offers,
    demand_params = DEMAND_PARAMS,
    strategic_generator = pac_strategic.strategic_generator,
    generator_colors = GENERATOR_COLORS,
)

savefig(p_pac_strategic, "outputs/plots/pay_as_clear_strategic_by_price_setter.png")
display(p_pac_strategic)
# -----------------------------
# 3. Pay-as-bid naive, no strategic rebidding
# Uses same physical clearing as base market; pays accepted offers.
# -----------------------------

pab_naive_payments = pay_as_bid_naive_payments(base_market)
CSV.write("outputs/tables/pay_as_bid_naive_payments.csv", pab_naive_payments)

# -----------------------------
# 4. Pay-as-bid strategic, all bidders rebid to marginal price
# Each nameplate offer equals base marginal price × accreditation.
# -----------------------------

pab_strategic_offers = rebid_all_to_marginal_price(
    GENERATORS;
    market = base_market,
    accreditation = ACCREDITATION,
)

pab_strategic_market = solve_capacity_market(
    GENERATORS;
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    offers = pab_strategic_offers,
    demand_params = DEMAND_PARAMS,
    silent = true,
)

pab_strategic_payments = pay_as_bid_naive_payments(pab_strategic_market)

CSV.write("outputs/tables/pay_as_bid_strategic_offers.csv", DataFrame(Generator = collect(keys(pab_strategic_offers)), Offer = collect(values(pab_strategic_offers))))
CSV.write("outputs/tables/pay_as_bid_strategic_resource_results.csv", pab_strategic_market.results)
CSV.write("outputs/tables/pay_as_bid_strategic_payments.csv", pab_strategic_payments)

p_pab_strategic = plot_pay_as_bid_rebids(
    base_market,
    pab_strategic_market;
    active_generators = GENERATORS,
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    base_offers = OFFER_PRICE,
    strategic_offers = pab_strategic_offers,
    demand_params = DEMAND_PARAMS,
    generator_colors = GENERATOR_COLORS,
)

savefig(p_pab_strategic, "outputs/plots/pay_as_bid_strategic_all_rebid_to_marginal_price.png")

# -----------------------------
# 5. VCG
# -----------------------------

vcg_results = calculate_vcg_results(
    base_market;
    active_generators = GENERATORS,
    cap_available = CAP_AVAILABLE,
    accreditation = ACCREDITATION,
    offers = OFFER_PRICE,
    demand_params = DEMAND_PARAMS,
)

CSV.write("outputs/tables/vcg_results.csv", vcg_results)

p_vcg_accredited = plot_vcg_prices(vcg_results, base_market,pac_strategic_market; basis = :accredited)
p_vcg_nameplate = plot_vcg_prices(vcg_results, base_market, pac_strategic_market; basis = :nameplate)

savefig(p_vcg_accredited, "outputs/plots/vcg_prices_accredited_basis.png")
savefig(p_vcg_nameplate, "outputs/plots/vcg_prices_nameplate_basis.png")

# -----------------------------
# Final mechanism summary
# -----------------------------

mechanism_summary = mechanism_summary_table(
    base_market = base_market,
    pac_strategic_market = pac_strategic_market,
    pab_naive_payments = pab_naive_payments,
    pab_strategic_market = pab_strategic_market,
    pab_strategic_payments = pab_strategic_payments,
    vcg_results = vcg_results,
)

round_numeric_columns!(mechanism_summary; digits = 2)

CSV.write("outputs/tables/mechanism_summary.csv", mechanism_summary)

println("\nBase market summary:")
display(base_market_summary)

println("\nMechanism summary:")
display(mechanism_summary)

println("\nMarginal price setter used for pay-as-clear strategic rebidding: ", pac_strategic.strategic_generator)
println("\nSaved tables to outputs/tables")
println("Saved plots to outputs/plots")
