# Cost Minimization in Height-Adjustable Pendant Cooperative Charging with Spatial Occupation Constraints

MATLAB code and simulation data for the HCSA experiments reported in the manuscript.

## Requirements

- MATLAB R2024a (the version used in the experiments)
- Optimization Toolbox for the exact benchmark (`intlinprog`)

## Reproduce the experiments

Open the repository root as the current MATLAB folder.

| MATLAB command | Result |
| --- | --- |
| `run_all_experiments` | Reruns the standard scenario, the 30 sensitivity settings, and the OPT benchmark. It clears previous generated outputs and exports all seven figures. |
| `run_OPT_experiment` | Replaces the previous exact benchmark data with a new run. Run `plots.run_paper_figures` afterward to refresh the figures. |
| `plots.run_paper_figures` | Exports all seven figures from the included CSVs to `output/figures/` in EPS, PNG, and editable MATLAB FIG formats. |

The standard scenario and each sensitivity setting use 100 instances. The exact benchmark uses four charging stations and 100 instances at each device count from 13 to 18, with seeds 101 through 200. The 60-second limit applies to the MILP solver call. Reported OPT times include generation and evaluation of station-pair configurations and the MILP solve. The included benchmark results certify an optimum for each of the 600 instances.

The plotting scripts are grouped in the MATLAB package folder `+plots/`. Run the commands above from the repository root without adding that folder to the MATLAB path.

## Implementation and data

- `run_experiments.m` implements HCSA, FBEA, the five comparison algorithms, and the exact benchmark. HCSA constructs one schedule by selecting the feasible extension with minimum average marginal cost at each iteration, as in Algorithms 1 and 2. The comparison algorithms are GBC-L, GBC-H, CSA-L, CSA-H, and HGBC.
- `experiment_config.mat` contains the experiment configuration. `physics_engine.m` computes the charging geometry and received power.
- `output/data/standard.csv` and `output/data/sensitivity_*.csv` contain per-instance results for the six scheduling algorithms.
- `output/data/milp_n13.csv` through `milp_n18.csv` contain per-instance costs, bounds, solver status, and times. `output/data/summary_exact.csv` supplies the two OPT figures.

