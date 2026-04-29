# Capacity Market Mechanism Comparison

Run from the project folder:

```julia
include("main.jl")
```

The project saves outputs to:

- `outputs/tables`
- `outputs/plots`

The mechanism summary includes:

1. Pay-as-clear
2. Pay-as-clear w/ strategic rebidding by price setter
3. Pay-as-bid (naive, no strategic)
4. Pay-as-bid (strategic; all bidders rebid to marginal price)
5. VCG

For each mechanism, the summary reports demand benefits, resource payments, and total system value defined as benefits minus payments.
