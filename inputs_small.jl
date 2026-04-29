# inputs.jl

const GENERATORS = [
    "Gas_CT",
    "Gas_CC",
    "Battery",
    "Demand_Response",
]

const CAP_AVAILABLE = Dict(
    "Gas_CT" => 500.0,            # 180 + 170 + 150
    "Gas_CC" => 600.0,            # 220 + 200 + 180
    "Battery" => 400.0,           # 150 + 130 + 120
    "Demand_Response" => 200.0,   # 80 + 70 + 50
)

const OFFER_PRICE = Dict(
    "Gas_CT" => 95.0,             # approx capacity-weighted average
    "Gas_CC" => 75.0,
    "Battery" => 93.6,
    "Demand_Response" => 101.5,
)

const ACCREDITATION = Dict(
    "Gas_CT" => 0.90,
    "Gas_CC" => 0.80,
    "Battery" => 0.70,
    "Demand_Response" => 0.50,
)

const DEMAND_PARAMS = (
    p_cap = 250.0,
    q_knee = 1100.0,
    target_capacity = 1200.0,
    price_at_target = 100.0,
    slope = (250.0 - 100.0) / (1200.0 - 1100.0),
)

const GENERATOR_COLORS = Dict(
    "Gas_CT" => :steelblue,
    "Gas_CC" => :darkorange,
    "Battery" => :seagreen,
    "Demand_Response" => :purple,
)