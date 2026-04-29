# output_functions.jl
# -----------------------------------------------------------------------------
# Utilities for saving result tables and plots.
# -----------------------------------------------------------------------------

using CSV
using DataFrames
using Plots

function ensure_output_dirs!(; output_dir::AbstractString = "outputs")
    tables_dir = joinpath(output_dir, "tables")
    plots_dir = joinpath(output_dir, "plots")

    mkpath(tables_dir)
    mkpath(plots_dir)

    return (
        output_dir = output_dir,
        tables_dir = tables_dir,
        plots_dir = plots_dir,
    )
end

function save_table(
    df::DataFrame,
    filename::AbstractString;
    tables_dir::AbstractString,
)
    path = joinpath(tables_dir, filename)
    CSV.write(path, df)
    println("Saved table: ", path)
    return path
end

function save_plot(
    p,
    filename::AbstractString;
    plots_dir::AbstractString,
)
    path = joinpath(plots_dir, filename)
    savefig(p, path)
    println("Saved plot: ", path)
    return path
end

function save_all_tables(
    tables::Dict{String, DataFrame};
    tables_dir::AbstractString,
)
    saved_paths = Dict{String, String}()

    for (filename, df) in tables
        saved_paths[filename] = save_table(df, filename; tables_dir = tables_dir)
    end

    return saved_paths
end

function save_all_plots(
    plots::Dict{String, Any};
    plots_dir::AbstractString,
)
    saved_paths = Dict{String, String}()

    for (filename, p) in plots
        saved_paths[filename] = save_plot(p, filename; plots_dir = plots_dir)
    end

    return saved_paths
end
