# inputs.jl

const GENERATORS = [
    "Gas_CT_1", "Gas_CT_2", "Gas_CT_3",
    "Gas_CC_1", "Gas_CC_2", "Gas_CC_3",
    "Battery_1", "Battery_2", "Battery_3",
    "Demand_Response_1", "Demand_Response_2", "Demand_Response_3",
]

const CAP_AVAILABLE = Dict(
    "Gas_CT_1" => 180.0,
    "Gas_CT_2" => 170.0,
    "Gas_CT_3" => 150.0,
    "Gas_CC_1" => 220.0,
    "Gas_CC_2" => 200.0,
    "Gas_CC_3" => 180.0,
    "Battery_1" => 150.0,
    "Battery_2" => 130.0,
    "Battery_3" => 120.0,
    "Demand_Response_1" => 80.0,
    "Demand_Response_2" => 70.0,
    "Demand_Response_3" => 50.0,
)

const OFFER_PRICE = Dict(
    "Gas_CT_1" => 92.0,
    "Gas_CT_2" => 96.0,
    "Gas_CT_3" => 98.0,
    "Gas_CC_1" => 72.0,
    "Gas_CC_2" => 75.0,
    "Gas_CC_3" => 78.0,
    "Battery_1" => 90.0,
    "Battery_2" => 92.0,
    "Battery_3" => 100.0,
    "Demand_Response_1" => 100.0,
    "Demand_Response_2" => 102.0,
    "Demand_Response_3" => 104.0,
)

const ACCREDITATION = Dict(
    "Gas_CT_1" => 0.90,
    "Gas_CT_2" => 0.90,
    "Gas_CT_3" => 0.90,
    "Gas_CC_1" => 0.80,
    "Gas_CC_2" => 0.80,
    "Gas_CC_3" => 0.80,
    "Battery_1" => 0.70,
    "Battery_2" => 0.70,
    "Battery_3" => 0.70,
    "Demand_Response_1" => 0.50,
    "Demand_Response_2" => 0.50,
    "Demand_Response_3" => 0.50,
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
