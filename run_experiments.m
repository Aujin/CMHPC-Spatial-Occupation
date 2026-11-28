function exp_status = run_experiments(GlobalConfig, Options)
% =========================================================================
% File: run_experiments.m
% Title: Experiment + Algorithm + Metrics + Simulation Engine
% Description:
%   Self-contained experiment runner. All scheduling algorithms, the
%   metric helpers, the random scenario generator, and the Monte Carlo
%   batch runner are defined as local functions in this file so there is
%   no cross-file symbol-resolution surface to debug. Plotting has been
%   removed per request.
%
%   PAPER-ALIGNMENT GUARANTEES (validated against the manuscript's
%   Algorithm 1 / Algorithm 2 pseudocode):
%
%     (P1) layer_powers{z} is descending per physics_engine.m, matching
%          the manuscript's "P_{jz} arranged in descending order".
%
%     (P2) All G_j outputs are demand-DESCENDING. The per-charger
%          pre-sorted cache `U_desc_by_j` is used everywhere; group_metrics
%          and FBEA both honour the demand-descending order, so position
%          k pairs with layer_powers{z}(k) (Theorem 2).
%
%     (P3) AMC = (C(G'_j, h'_j) - C(G_j, h_j)) / |G'_j \ G_j| is computed
%          using the EXACT same cost formula as the final evaluation.
%          Both use the cached E_matrix(j,i) so AMC partial sums and the
%          final total cost are guaranteed identical.
%
%     (P4) FBEA enumerates ALL heights z in H for every call (including
%          when the station is already active), matching Algorithm 2.
%
%     (P5) system_cost does NOT re-choose a height for active stations;
%          it uses the (j, z) committed by HCSA / CSA exactly as written.
%
%   PERFORMANCE NOTES:
%     - E_matrix(j,i) is built once per scenario; demand lookups are O(1).
%     - For each charger j, U_desc_by_j (descending) and U_asc_by_j
%       (ascending) index vectors are computed once.
% =========================================================================
    if nargin < 2
        Options = struct();
    end
    exp_status = struct();
    exp_status.Exp1_completed  = false;
    exp_status.Exp2_completed  = false;
    exp_status.Exp3_completed  = false;
    exp_status.Exp1_has_output = false;
    exp_status.Exp2_has_output = false;
    exp_status.Exp3_has_output = false;

    Enable_Exp1_Standard    = get_option(Options, 'Exp1', true);
    Enable_Exp2_Sensitivity = get_option(Options, 'Exp2', true);
    Enable_Exp3_OPT         = get_option(Options, 'Exp3', false);

    if isfield(Options, 'OutputDir')
        data_patterns = {};
        figure_names = {};
        log_names = {};
        if Enable_Exp1_Standard
            data_patterns = [data_patterns, {'standard.csv'}];
            log_names = [log_names, {'standard'}];
        end
        if Enable_Exp2_Sensitivity
            data_patterns = [data_patterns, {'sensitivity_*.csv'}];
            figure_names = [figure_names, {'picN','picM','picE','picB','picA'}];
            log_names = [log_names, {'sensitivity'}];
        end
        if Enable_Exp3_OPT
            data_patterns = [data_patterns, {'milp_n*.csv','exact_n*.csv','summary_exact.csv'}];
            figure_names = [figure_names, {'picExactCost','picExactTime'}];
            log_names = [log_names, {'opt'}];
        end
        clear_generated_files(Options.OutputDir, data_patterns);
        if isfield(Options, 'FigureDir')
            clear_generated_files(Options.FigureDir, strcat(figure_names, '.*'));
        end
        if ~isempty(log_names)
            log_dir = get_option(Options, 'LogDir', fullfile(Options.OutputDir, 'logs'));
            clear_generated_files(log_dir, strcat('*', log_names, '*.log'));
            diary(fullfile(log_dir, [strjoin(log_names, '_') '.log']));
            log_cleanup = onCleanup(@() diary('off')); %#ok<NASGU>
        end
    end

    algorithms = {'CSA-H', 'CSA-L', 'GBC-H', 'GBC-L', 'HCSA'};

    % ---------------------------------------------------------------------
    % Experiment 1: Standard Scenario
    % ---------------------------------------------------------------------
    if get_option(Options, 'IncludeHGBC', true)
        algorithms{end+1} = 'HGBC';
    end

    if Enable_Exp1_Standard
        fprintf('\n=================================================================\n');
        fprintf('[Exp 1] Standard Scenario Performance (n=%d, m=%d, Sims=%d)\n', ...
            GlobalConfig.num_MRSDs, GlobalConfig.num_chargers, GlobalConfig.sim_cnt_exp1);
        fprintf('=================================================================\n');

        Config = GlobalConfig;
        Config.num_simulations = GlobalConfig.sim_cnt_exp1;

        [avg_costs, avg_times, ~, extra_metrics, raw] = simulation_engine(Config, algorithms);
        save_revision_rows(Options, 'standard', Config, algorithms, raw);

        exp_status.Exp1_has_output = ~isempty(avg_costs) && all(avg_costs > 0);
        if exp_status.Exp1_has_output
            fprintf('\n>>> [Exp 1] Output check: PASSED - All algorithms produced valid results.\n');
        else
            fprintf('\n>>> [Exp 1] Output check: FAILED - Some algorithms did not produce valid results!\n');
        end

        fprintf('\n>>> Exp 1 Statistical Report:\n');
        fprintf('---------------------------------------------------------------------------------------------------\n');
        fprintf('| %-10s | %-12s | %-12s | %-15s | %-12s | %-12s |\n', ...
            'Algorithm', 'Avg Cost', 'Time(s)', 'Active Chargers', 'Svc Time(h)', 'Improv.(%)');
        fprintf('---------------------------------------------------------------------------------------------------\n');

        idx_hcsa  = find(strcmp(algorithms, 'HCSA'));
        if ~isempty(idx_hcsa)
            hcsa_cost = avg_costs(idx_hcsa);
        else
            hcsa_cost = inf;
        end

        fprintf('\n=== Exp1 Summary Data (n=%d, m=%d) ===\n', GlobalConfig.num_MRSDs, GlobalConfig.num_chargers);
        fprintf('%-10s | %-12s | %-12s | %-15s | %-12s | %-12s\n', ...
            'Algorithm', 'Avg Cost', 'Time(s)', 'Active Chargers', 'Svc Time(h)', 'Improv.(%)');
        fprintf('---------------------------------------------------------------------------------------------------\n');
        for k = 1:length(algorithms)
            curr_cost = avg_costs(k);
            if strcmp(algorithms{k}, 'HCSA')
                improv_str = '-';
            else
                imp_val = (curr_cost - hcsa_cost) / curr_cost * 100;
                improv_str = sprintf('%.2f%%', imp_val);
            end
            fprintf('%-10s | %-12.2f | %-12.4f | %-15.2f | %-12.2f | %-12s\n', ...
                algorithms{k}, curr_cost, avg_times(k), ...
                extra_metrics.avg_active_chargers(k), extra_metrics.avg_service_time(k), improv_str);
        end
        fprintf('---------------------------------------------------------------------------------------------------\n');

        exp_status.Exp1_completed = true;
    end

    % ---------------------------------------------------------------------
    % Experiment 2: Parameter Sensitivity Analysis
    % ---------------------------------------------------------------------
    if Enable_Exp2_Sensitivity
        fprintf('\n[Exp 2] Parameter Sensitivity Analysis (Sims per point: %d)...\n', GlobalConfig.sim_cnt_exp2);

        algorithms_exp2 = get_option(Options, 'SensitivityAlgorithms', algorithms);
        exp2_output_ok = true;

        BaseCfg = GlobalConfig;
        BaseCfg.num_simulations = GlobalConfig.sim_cnt_exp2;

        % --- 2.1 Varying MRSD Number (n) ---
        fprintf('   -> [1/5] Varying n...\n');
        param_range_n = 70:10:120;
        results_n      = zeros(length(param_range_n), length(algorithms_exp2));
        results_time_n = zeros(length(param_range_n), length(algorithms_exp2));
        for i = 1:length(param_range_n)
            Cfg = BaseCfg; Cfg.num_MRSDs = param_range_n(i);
            [c, t] = run_simulation_batch(Cfg, algorithms_exp2, Options, sprintf('sensitivity_n_%d', param_range_n(i)));
            if isempty(c) || any(c <= 0)
                exp2_output_ok = false;
                fprintf('      [WARNING] Simulation at n=%d did not produce valid output!\n', param_range_n(i));
            end
            results_n(i, :)      = c;
            results_time_n(i, :) = t;
        end
        fprintf('\n=== Exp2_1_Cost_vs_n Data ===\n');
        print_exp2_block('n', param_range_n, results_n, algorithms_exp2);

        % --- 2.2 Varying Charger Number (m) ---
        fprintf('   -> [2/5] Varying m...\n');
        param_range_m = 26:2:36;
        results_m      = zeros(length(param_range_m), length(algorithms_exp2));
        results_time_m = zeros(length(param_range_m), length(algorithms_exp2));
        for i = 1:length(param_range_m)
            Cfg = BaseCfg; Cfg.num_chargers = param_range_m(i);
            [c, t] = run_simulation_batch(Cfg, algorithms_exp2, Options, sprintf('sensitivity_m_%d', param_range_m(i)));
            if isempty(c) || any(c <= 0)
                exp2_output_ok = false;
                fprintf('      [WARNING] Simulation at m=%d did not produce valid output!\n', param_range_m(i));
            end
            results_m(i, :)      = c;
            results_time_m(i, :) = t;
        end
        fprintf('\n=== Exp2_2_Cost_vs_m Data ===\n');
        print_exp2_block('m', param_range_m, results_m, algorithms_exp2);

        % --- 2.3 Varying Energy Demand Range ---
        fprintf('   -> [3/5] Varying Energy Demand...\n');
        starts_2_3 = 100:50:350; ends_2_3 = 150:50:400;
        x_labels_2_3 = strings(1, length(starts_2_3));
        results_2_3  = zeros(length(starts_2_3), length(algorithms_exp2));
        for i = 1:length(starts_2_3)
            Cfg = BaseCfg; Cfg.energy_demand_range = [starts_2_3(i), ends_2_3(i)];
            [c, ~] = run_simulation_batch(Cfg, algorithms_exp2, Options, sprintf('sensitivity_energy_%d', i));
            if isempty(c) || any(c <= 0)
                exp2_output_ok = false;
                fprintf('      [WARNING] Simulation at Energy=[%d,%d] did not produce valid output!\n', starts_2_3(i), ends_2_3(i));
            end
            results_2_3(i, :) = c;
            x_labels_2_3(i) = sprintf('[%d,%d]', starts_2_3(i), ends_2_3(i));
        end
        fprintf('\n=== Exp2_3_Cost_vs_Energy Data ===\n');
        print_exp2_block_labels('Energy Range', x_labels_2_3, results_2_3, algorithms_exp2);

        % --- 2.4 Varying Move Cost ---
        fprintf('   -> [4/5] Varying Move Cost...\n');
        starts_2_4 = 3:2:13; ends_2_4 = 8:2:18;
        x_labels_2_4 = strings(1, length(starts_2_4));
        results_2_4  = zeros(length(starts_2_4), length(algorithms_exp2));
        for i = 1:length(starts_2_4)
            Cfg = BaseCfg; Cfg.move_cost_range = [starts_2_4(i), ends_2_4(i)];
            [c, ~] = run_simulation_batch(Cfg, algorithms_exp2, Options, sprintf('sensitivity_move_%d', i));
            if isempty(c) || any(c <= 0)
                exp2_output_ok = false;
                fprintf('      [WARNING] Simulation at MoveCost=[%d,%d] did not produce valid output!\n', starts_2_4(i), ends_2_4(i));
            end
            results_2_4(i, :) = c;
            x_labels_2_4(i) = sprintf('[%d,%d]', starts_2_4(i), ends_2_4(i));
        end
        fprintf('\n=== Exp2_4_Cost_vs_MoveCost Data ===\n');
        print_exp2_block_labels('Move Cost Range', x_labels_2_4, results_2_4, algorithms_exp2);

        % --- 2.5 Varying Base Charging Price ---
        fprintf('   -> [5/5] Varying Base Price...\n');
        starts_2_5 = 15:5:40; ends_2_5 = 20:5:45;
        x_labels_2_5 = strings(1, length(starts_2_5));
        results_2_5  = zeros(length(starts_2_5), length(algorithms_exp2));
        for i = 1:length(starts_2_5)
            Cfg = BaseCfg; Cfg.price_base_range = [starts_2_5(i), ends_2_5(i)];
            [c, ~] = run_simulation_batch(Cfg, algorithms_exp2, Options, sprintf('sensitivity_base_%d', i));
            if isempty(c) || any(c <= 0)
                exp2_output_ok = false;
                fprintf('      [WARNING] Simulation at BasePrice=[%d,%d] did not produce valid output!\n', starts_2_5(i), ends_2_5(i));
            end
            results_2_5(i, :) = c;
            x_labels_2_5(i) = sprintf('[%d,%d]', starts_2_5(i), ends_2_5(i));
        end
        fprintf('\n=== Exp2_5_Cost_vs_BasePrice Data ===\n');
        print_exp2_block_labels('Base Price Range', x_labels_2_5, results_2_5, algorithms_exp2);

        % --- 2.7 Running Time vs. Number of MRSDs (n) ---
        fprintf('   -> [timing] Printing Running Time vs n...\n');
        fprintf('\n=== Exp2_7_Time_vs_n Data ===\n');
        fprintf('X-axis (n): [%s]\n', num2str(param_range_n));
        for k = 1:length(algorithms_exp2)
            fprintf('%s Y-axis (s): [%s]\n', algorithms_exp2{k}, num2str(results_time_n(:, k)', '%.4f '));
        end

        % --- 2.8 Running Time vs. Number of Chargers (m) ---
        fprintf('   -> [timing] Printing Running Time vs m...\n');
        fprintf('\n=== Exp2_8_Time_vs_m Data ===\n');
        fprintf('X-axis (m): [%s]\n', num2str(param_range_m));
        for k = 1:length(algorithms_exp2)
            fprintf('%s Y-axis (s): [%s]\n', algorithms_exp2{k}, num2str(results_time_m(:, k)', '%.4f '));
        end

        exp_status.Exp2_has_output = exp2_output_ok;
        if exp2_output_ok
            fprintf('\n>>> [Exp 2] Output check: PASSED - All simulation points produced valid results.\n');
        else
            fprintf('\n>>> [Exp 2] Output check: FAILED - Some simulation points did not produce valid results!\n');
        end
        fprintf('   -> Exp 2 Completed.\n');
        exp_status.Exp2_completed = true;
    end
    % Experiment 3: HCSA vs OPT (small scale)
    % ---------------------------------------------------------------------
    if Enable_Exp3_OPT
        fprintf('\n=================================================================\n');
        n_range = get_option(Options, 'OptNRange', 13:18);
        opt_m = get_option(Options, 'OptChargers', 4);
        fprintf('[Exp 3] HCSA vs optimization benchmark (m=%d, n=%s)\n', opt_m, mat2str(n_range));
        fprintf('=================================================================\n');

        Exp3Config = GlobalConfig;
        Exp3Config.num_chargers    = opt_m;
        Exp3Config.num_simulations = GlobalConfig.sim_cnt_exp3;
        opt_method = validatestring(get_option(Options, 'OptMethod', 'milp'), ...
            {'enumeration', 'milp', 'crosscheck'});
        Exp3Config.opt_max_time = get_option(Options, 'OptMaxTime', 60);
        algorithms_opt = {'HCSA', 'OPT'};
        if strcmp(opt_method, 'milp')
            algorithms_opt = {'HCSA', 'MILP'};
        elseif strcmp(opt_method, 'crosscheck')
            algorithms_opt{end+1} = 'MILP';
        end

        fprintf('\n=== Exp3 Summary Data ===\n');
        if ~strcmp(opt_method, 'milp')
            fprintf('n | HCSA cost | OPT cost | Gap / OPT (%%) | HCSA time (s) | OPT time (s)\n');
        end
        for n_v = n_range
            Cfg = Exp3Config;
            Cfg.num_MRSDs = n_v;
            [ac, at, ~, ~, raw] = simulation_engine(Cfg, algorithms_opt);
            if any(strcmp(algorithms_opt, 'MILP'))
                report_milp(Options, n_v, Cfg, raw, strcmp(opt_method, 'crosscheck'));
            end
            if ~strcmp(opt_method, 'milp')
                save_revision_rows(Options, sprintf('exact_n%d', n_v), Cfg, algorithms_opt, raw);
            else
                continue;
            end
            gap = (ac(1) - ac(2)) / ac(2) * 100;
            fprintf('%d | %.2f | %.2f | %.2f%% | %.4f | %.4f\n', n_v, ac(1), ac(2), gap, at(1), at(2));
        end

        exp_status.Exp3_has_output = true;
        exp_status.Exp3_completed   = true;
    end
end

% =========================================================================
% Local function: scenario_generator
% =========================================================================
function Scenario = scenario_generator(Config, seed)
    rng(seed);
    Scenario.mrsd_pos    = rand(2, Config.num_MRSDs)  .* Config.grid_size';
    Scenario.mrsd_dest   = rand(2, Config.num_MRSDs)  .* Config.grid_size';
    Scenario.charger_pos = rand(2, Config.num_chargers) .* Config.grid_size';
    Scenario.demand = Config.energy_demand_range(1) + ...
        rand(1, Config.num_MRSDs) * diff(Config.energy_demand_range);
    Scenario.A_j  = Config.price_base_range(1) + ...
        rand(1, Config.num_chargers) * diff(Config.price_base_range);
    Scenario.T_th = Config.time_threshold_range(1) + ...
        rand(1, Config.num_chargers) * diff(Config.time_threshold_range);
    Scenario.a_j  = Config.price_unit_range(1) + ...
        rand(1, Config.num_chargers) * diff(Config.price_unit_range);
    if length(Config.move_cost_range) == 2
        Scenario.move_cost_coeff = Config.move_cost_range(1) + ...
            rand(1, Config.num_MRSDs) * diff(Config.move_cost_range);
    else
        Scenario.move_cost_coeff = ones(1, Config.num_MRSDs) * Config.move_cost_range(1);
    end
end

% =========================================================================
% Local function: precompute_demands
%   Builds the cached data structures used by FBEA, CSA, and GBC:
%     E_matrix(j, i)            -- demand of MRSD i w.r.t. charger j
%     U_desc_by_j{j}            -- MRSD indices in DESCENDING demand
%     U_asc_by_j{j}             -- MRSD indices in ASCENDING demand
% =========================================================================
function Cache = precompute_demands(Scenario, Config)
    m = Config.num_chargers;
    n = Config.num_MRSDs;
    E_matrix = zeros(m, n);
    for j = 1:m
        c_pos = Scenario.charger_pos(:, j);
        for i = 1:n
            d_move = norm(Scenario.mrsd_pos(:, i) - c_pos) + ...
                     norm(c_pos - Scenario.mrsd_dest(:, i));
            E_matrix(j, i) = Scenario.demand(i) + d_move * Scenario.move_cost_coeff(i);
        end
    end
    U_desc = cell(m, 1);
    U_asc  = cell(m, 1);
    for j = 1:m
        [~, ord_desc] = sort(E_matrix(j, :), 'descend');
        [~, ord_asc]  = sort(E_matrix(j, :), 'ascend');
        U_desc{j} = ord_desc;
        U_asc{j}  = ord_asc;
    end
    Cache.E_matrix    = E_matrix;
    Cache.U_desc_by_j = U_desc;
    Cache.U_asc_by_j  = U_asc;
end

% =========================================================================
% Local function: sort_desc_by_demand
%   Returns `ids` re-ordered so that the i-th element has the i-th
%   LARGEST demand w.r.t. charger j (Theorem-2 alignment, paper P2).
% =========================================================================
function ids_sorted = sort_desc_by_demand(Cache, ids, j)
    if isempty(ids)
        ids_sorted = ids;
        return;
    end
    E = Cache.E_matrix(j, ids);
    [~, ord] = sort(E, 'descend');
    ids_sorted = ids(ord);
end

% =========================================================================
% Local function: group_metrics
%   grp MUST already be demand-DESCENDING (the caller is responsible).
%   Uses cached E_matrix to avoid recomputing per-MRSD movement energy.
% =========================================================================
function metrics = group_metrics(Cache, Scenario, grp, j, z, Config)
    metrics.cost      = 0;
    metrics.T_service = 0;
    if isempty(grp)
        return;
    end
    avail_powers = Config.layer_powers{z};
    num_mrd      = length(grp);
    if length(avail_powers) < num_mrd
        metrics.cost      = inf;
        metrics.T_service = inf;
        return;
    end
    demands           = Cache.E_matrix(j, grp);
    assigned_powers   = avail_powers(1:num_mrd);
    time_per_mrsd_s   = demands ./ assigned_powers;
    T_service_s       = max(time_per_mrsd_s);
    T_service_h       = T_service_s / 3600;

    if T_service_h <= Scenario.T_th(j)
        cost = Scenario.A_j(j);
    else
        cost = Scenario.A_j(j) + Scenario.a_j(j) * (T_service_h - Scenario.T_th(j));
    end
    metrics.cost      = cost;
    metrics.T_service = T_service_h;
end

% =========================================================================
% Local function: system_cost
%   Faithful re-evaluation of the FINAL commitment. Uses cached E_matrix
%   so the formula is identical to the per-iteration group_metrics used
%   during FBEA (P3).
% =========================================================================
function [total, final_assign] = system_cost(Cache, Config, Scenario, assignment)
    total        = 0;
    final_assign = assignment;
    for j = 1:Config.num_chargers
        grp = find(assignment(:,1) == j);
        if isempty(grp)
            continue;
        end
        z = assignment(grp(1), 2);
        if z <= 0
            metrics.cost = inf;
        else
            grp_sorted  = sort_desc_by_demand(Cache, grp, j);
            metrics     = group_metrics(Cache, Scenario, grp_sorted, j, z, Config);
        end
        if isinf(metrics.cost)
            total = total + 1e9;            % loud penalty for invalid (j,z)
        else
            total = total + metrics.cost;
        end
    end
end

% =========================================================================
% Local function: capacity_of
%   Spot count at height z, matching the manuscript's q_{jz}.
% =========================================================================
function q = capacity_of(z, Config)
    q = Config.height_capacities(z)^2;
end

function value = get_option(Options, name, fallback)
    if isfield(Options, name)
        value = Options.(name);
    else
        value = fallback;
    end
end

function validate_result(res, Config)
    assignment = res.assignment;
    if ~isequal(size(assignment), [Config.num_MRSDs, 2]) || ...
            any(assignment(:,1) < 1 | assignment(:,1) > Config.num_chargers) || ...
            any(assignment(:,2) < 1 | assignment(:,2) > Config.height_levels) || ...
            ~isfinite(res.total_cost)
        error('Algorithm returned an incomplete or invalid assignment.');
    end
    for j = 1:Config.num_chargers
        grp = find(assignment(:,1) == j);
        if ~isempty(grp)
            z = assignment(grp(1),2);
            if any(assignment(grp,2) ~= z) || numel(grp) > capacity_of(z, Config)
                error('Algorithm violated station height consistency or capacity.');
            end
        end
    end
end

function save_revision_rows(Options, tag, Config, algorithms, raw)
    if ~isfield(Options, 'OutputDir')
        return;
    end
    output_dir = Options.OutputDir;
    if ~exist(output_dir, 'dir')
        mkdir(output_dir);
    end
    n_runs = Config.num_simulations;
    n_algos = numel(algorithms);
    seed_start = get_option(Config, 'seed_start', 1);
    Seed = reshape(repelem((seed_start:seed_start+n_runs-1)', n_algos), [], 1);
    Algorithm = repmat(string(algorithms(:)), n_runs, 1);
    Cost = reshape(raw.costs', [], 1);
    RuntimeSeconds = reshape(raw.times', [], 1);
    ActiveChargers = reshape(raw.active_chargers', [], 1);
    MeanServiceHours = reshape(raw.service_times', [], 1);
    T = table(Seed, Algorithm, Cost, RuntimeSeconds, ActiveChargers, MeanServiceHours);
    writetable(T, fullfile(output_dir, [tag '.csv']));
    fprintf('Saved %s: %d instances, actual seeds %d--%d.\n',tag,n_runs,seed_start,seed_start+n_runs-1);
end

% =========================================================================
% Local function: run_simulation_batch
% =========================================================================
function [avg_costs, avg_times] = run_simulation_batch(Config, algorithms, Options, tag)
    if nargin < 3
        Options = struct();
    end
    if nargin < 4
        tag = 'batch';
    end
    [c, t, ~, ~, raw] = simulation_engine(Config, algorithms);
    save_revision_rows(Options, tag, Config, algorithms, raw);
    avg_costs = c;
    avg_times = t;
end

% =========================================================================
% Local function: simulation_engine
% =========================================================================
function [avg_costs, avg_times, best_sample, extra_metrics, raw] = simulation_engine(Config, algorithms)
    num_algos = length(algorithms);
    costs       = zeros(Config.num_simulations, num_algos);
    times       = zeros(Config.num_simulations, num_algos);
    act_charger = zeros(Config.num_simulations, num_algos);
    svc_time    = zeros(Config.num_simulations, num_algos);
    solver = cell(Config.num_simulations, 1);

    seed_start = get_option(Config, 'seed_start', 1);
    seeds = seed_start + (0:Config.num_simulations-1);
    for s = 1:Config.num_simulations
        [costs(s,:), times(s,:), act_charger(s,:), svc_time(s,:), solver{s}] = ...
            single_run(Config, seeds(s), algorithms);
    end

    avg_costs = mean(costs, 1);
    avg_times = mean(times, 1);
    extra_metrics.avg_active_chargers = mean(act_charger, 1);
    extra_metrics.avg_service_time    = mean(svc_time, 1);
    best_sample = [];
    raw.seeds = seeds(:);
    raw.costs = costs;
    raw.times = times;
    raw.active_chargers = act_charger;
    raw.service_times = svc_time;
    raw.solver = solver;
end

function [c_row, t_row, ac_row, st_row, solver] = single_run(Config, seed, algorithms)
    Scenario = scenario_generator(Config, seed);
    Cache    = precompute_demands(Scenario, Config);
    num      = length(algorithms);
    c_row    = zeros(1, num);
    t_row    = zeros(1, num);
    ac_row   = zeros(1, num);
    st_row   = zeros(1, num);
    solver = [];
    for k = 1:num
        algo    = algorithms{k};
        % Preserve existing per-algorithm seeds when dropping two baselines.
        stable_names = {'CSA-H','CSA-L','GBC-H','GBC-L','HCSA','OPT','HGBC','MILP'};
        stable_ids = [1,2,4,5,7,8,9,10];
        stable_id = stable_ids(strcmp(stable_names,algo));
        rng(1000000 + 100 * seed + stable_id);
        t_start = tic;
        switch algo
            case 'HCSA'
                res = run_HCSA(Cache, Config, Scenario);
                hcsa = res;
            case 'HGBC'
                res = run_GBC(Cache, Config, Scenario, 1:Config.height_levels);
            case 'MILP'
                [res, solver] = run_MILP(Cache, Config, Scenario, hcsa);
            case 'CSA-H',   res = run_CSA(Cache, Config, Scenario, Config.comp_fixed_high);
            case 'CSA-L',   res = run_CSA(Cache, Config, Scenario, Config.comp_fixed_low);
            case 'GBC-H',   res = run_GBC(Cache, Config, Scenario, Config.comp_fixed_high);
            case 'GBC-L',   res = run_GBC(Cache, Config, Scenario, Config.comp_fixed_low);
            case 'OPT', res = run_OPT(Cache, Config, Scenario);
            otherwise,      error('Unknown algorithm: %s', algo);
        end
        validate_result(res, Config);
        t_elapsed = toc(t_start);
        c_row(k) = res.total_cost;
        t_row(k) = t_elapsed;
        active_mask = false(1, Config.num_chargers);
        if ~isempty(res.assignment) && any(res.assignment(:,1) > 0)
            active_mask(unique(res.assignment(res.assignment(:,1) > 0, 1))) = true;
        end
        ac_row(k) = sum(active_mask);
        total_st = 0; count_st = 0;
        for j_idx = find(active_mask)
            grp = find(res.assignment(:,1) == j_idx);
            if ~isempty(grp)
                z = res.assignment(grp(1), 2);
                if z > 0
                    grp_sorted = sort_desc_by_demand(Cache, grp, j_idx);
                    m_grp      = group_metrics(Cache, Scenario, grp_sorted, j_idx, z, Config);
                    total_st   = total_st + m_grp.T_service;
                    count_st   = count_st + 1;
                end
            end
        end
        if count_st > 0
            st_row(k) = total_st / count_st;
        else
            st_row(k) = 0;
        end
    end
end

% =========================================================================
% Local function: FBEA  (manuscript Algorithm 2)
%   Lines map 1-to-1 to the manuscript's Algorithm 2.
% =========================================================================
function [G_cand, h_cand, amc] = FBEA(Cache, Config, Scenario, j, G_j, h_j, U)
    G_j = sort_desc_by_demand(Cache, G_j, j);
    v_cand = inf;
    G_cand = G_j;
    h_cand = h_j;
    amc    = inf;

    % U must be in demand-ASCENDING order for the FBEA prefix loop.
    E_U = Cache.E_matrix(j, U);
    [~, ord_asc] = sort(E_U, 'ascend');
    U_sorted = U(ord_asc(:)');

    for z = 1:Config.height_levels
        q   = capacity_of(z, Config);
        R   = q - length(G_j);
        if R <= 0
            continue;
        end
        k_cap = min(length(U_sorted), R);

        for w = 1:k_cap
            cand_set   = U_sorted(1:w);
            G_new_raw  = [G_j(:)' , cand_set];
            G_new      = sort_desc_by_demand(Cache, G_new_raw, j);
            m_new      = group_metrics(Cache, Scenario, G_new, j, z, Config);
            m_old      = group_metrics(Cache, Scenario, G_j,   j, h_j, Config);
            if isinf(m_new.cost) || isinf(m_old.cost)
                continue;
            end
            d_cost    = m_new.cost - m_old.cost;
            amc_w     = d_cost / w;
            if amc_w < v_cand
                v_cand = amc_w;
                G_cand = G_new;
                h_cand = z;
                amc    = amc_w;
            end
        end
    end
end

% =========================================================================
% Local function: run_HCSA  (manuscript Algorithm 1)
% =========================================================================
function res = run_HCSA(Cache, Config, Scenario)
    n = Config.num_MRSDs; m = Config.num_chargers;
    unassigned = 1:n;
    assignment = zeros(n, 2);
    h_state    = ones(m, 1);
    accumulated_delta = 0;

    while ~isempty(unassigned)
        best_amc  = inf;
        best_move = [];

        for j = 1:m
            curr_grp = find(assignment(:,1) == j);
            [G_cand_j, h_cand_j, amc_j] = ...
                FBEA(Cache, Config, Scenario, j, curr_grp, h_state(j), unassigned);
            if amc_j < best_amc
                best_amc  = amc_j;
                best_move = struct('j', j, 'z', h_cand_j, 'add', ...
                                   setdiff(G_cand_j, curr_grp, 'stable'));
            end
        end

        assert(~isempty(best_move), 'HCSA found no feasible extension for the remaining devices.');

        h_state(best_move.j) = best_move.z;
        accumulated_delta = accumulated_delta + best_amc * numel(best_move.add);
        % Sync z for ALL existing MRSDs in this charger, not just newly
        % added ones -- otherwise system_cost's `z = assignment(grp(1),2)`
        % may pick a z whose capacity is too small for the full group.
        existing_in_j = find(assignment(:,1) == best_move.j);
        assignment(existing_in_j, 2) = best_move.z;
        assignment(best_move.add, :) = ...
            repmat([best_move.j, best_move.z], length(best_move.add), 1);
        unassigned = setdiff(unassigned, best_move.add, 'stable');
    end

    [total_cost, ~] = system_cost(Cache, Config, Scenario, assignment);
    assert(abs(total_cost - accumulated_delta) <= 1e-8 * max(1, total_cost), ...
        'HCSA incremental costs do not telescope to the final total.');
    res.total_cost = total_cost;
    res.assignment = assignment;
    res.Scenario   = Scenario;
end

% =========================================================================
% Local function: run_CSA  (fixed-height AMC baseline)
% =========================================================================
function res = run_CSA(Cache, Config, Scenario, fixed_level)
    FIXED_Z = fixed_level;
    n = Config.num_MRSDs; m = Config.num_chargers;
    unassigned = 1:n;
    assignment = zeros(n, 2);
    accumulated_delta = 0;

    while ~isempty(unassigned)
        best_amc  = inf;
        best_move = [];

        for j = 1:m
            curr_grp = find(assignment(:,1) == j);
            curr_grp = sort_desc_by_demand(Cache, curr_grp, j);

            z = FIXED_Z;
            q = capacity_of(z, Config);
            R = q - length(curr_grp);
            if R <= 0
                continue;
            end

            E_U = Cache.E_matrix(j, unassigned);
            [~, ord_asc] = sort(E_U, 'ascend');
            U_sorted = unassigned(ord_asc(:)');
            k_cap = min(length(U_sorted), R);

            for w = 1:k_cap
                cand_set = U_sorted(1:w);
                G_new    = sort_desc_by_demand(Cache, [curr_grp(:)' , cand_set], j);
                m_new    = group_metrics(Cache, Scenario, G_new, j, z, Config);
                m_old    = group_metrics(Cache, Scenario, curr_grp, j, z, Config);
                d_cost   = m_new.cost - m_old.cost;
                amc_w    = d_cost / w;
                if amc_w < best_amc
                    best_amc  = amc_w;
                    best_move = struct('j', j, 'z', z, 'add', ...
                                       setdiff(G_new, curr_grp, 'stable'));
                end
            end
        end

        if isempty(best_move)
            break;
        end

        accumulated_delta = accumulated_delta + best_amc * numel(best_move.add);
        assignment(best_move.add, :) = ...
            repmat([best_move.j, best_move.z], length(best_move.add), 1);
        unassigned = setdiff(unassigned, best_move.add, 'stable');
    end

    [total_cost, ~] = system_cost(Cache, Config, Scenario, assignment);
    assert(abs(total_cost - accumulated_delta) <= 1e-8 * max(1, total_cost), ...
        'CSA incremental costs do not telescope to the final total.');
    res.total_cost = total_cost;
    res.assignment = assignment;
    res.Scenario   = Scenario;
end

% =========================================================================
% Local function: run_GBC  (fixed-height, fixed-capacity baseline)
% =========================================================================
function res = run_GBC(Cache, Config, Scenario, fixed_level)
    n = Config.num_MRSDs; m = Config.num_chargers;
    assignment = zeros(n, 2);
    unassigned = 1:n;

    for j = 1:m
        if isempty(unassigned)
            break;
        end
        % Keep the GBC fill rule, then minimize cost among equally full choices.
        counts = min(numel(unassigned), arrayfun(@(z) capacity_of(z, Config), fixed_level));
        count = max(counts);
        if count == 0
            continue;
        end
        E_U = Cache.E_matrix(j, unassigned);
        [~, ord_asc] = sort(E_U, 'ascend');
        pick_idx = ord_asc(1:count);
        heights = fixed_level(counts == count);
        chosen_height = heights(1);
        if numel(heights) > 1
            grp = sort_desc_by_demand(Cache, unassigned(pick_idx), j);
            best_cost = inf;
            for z = heights
                metrics = group_metrics(Cache, Scenario, grp, j, z, Config);
                if metrics.cost < best_cost
                    chosen_height = z;
                    best_cost = metrics.cost;
                end
            end
        end
        assignment(unassigned(pick_idx), :) = repmat([j, chosen_height], count, 1);
        unassigned(pick_idx) = [];
    end

    [total_cost, ~] = system_cost(Cache, Config, Scenario, assignment);
    res.total_cost = total_cost;
    res.assignment = assignment;
    res.Scenario   = Scenario;
end

% =========================================================================
% Local function: exhaustive run_OPT
% =========================================================================

function [res, info] = run_MILP(Cache, Config, Scenario, incumbent)
    if Config.num_MRSDs <= 15 || ...
            (Config.num_chargers == 4 && Config.num_MRSDs <= 19)
        [res, info] = run_group_MILP(Cache, Config, Scenario, incumbent);
        return;
    end
    % One binary per device/spot pair and one per station/height.
    % The continuous station/height variable measures hours above the base fee.
    n = Config.num_MRSDs;
    m = Config.num_chargers;
    Z = Config.height_levels;
    heights = reshape(1:m*Z, m, Z);
    station = [];
    height_id = [];
    power = [];
    for z = 1:Z
        q = min(n, capacity_of(z, Config));
        station = [station, repelem(1:m, q)]; %#ok<AGROW>
        height_id = [height_id, repelem(heights(:,z)', q)]; %#ok<AGROW>
        power = [power, repmat(reshape(Config.layer_powers{z}(1:q),1,[]),1,m)]; %#ok<AGROW>
    end
    slots = numel(power);
    x = reshape(1:n*slots, n, slots);
    y = n*slots + heights;
    overtime = n*slots + m*Z + (1:m*Z);
    nvars = overtime(end);
    f = [zeros(n*slots,1); repmat(Scenario.A_j(:),Z,1); repmat(Scenario.a_j(:),Z,1)];
    ub = [ones(n*slots+m*Z,1); inf(m*Z,1)];

    % Exactly one spot per device and at most one height per station.
    device_rows = repmat((1:n)', slots, 1);
    Aeq = sparse(device_rows, x(:), 1, n, nvars);
    open = sparse(repmat((1:m)',Z,1), y(:), 1, m, nvars);
    slot_rows = repelem((1:slots)', n);
    occupied = sparse(slot_rows, x(:), 1, slots, nvars);
    occupied = occupied - sparse((1:slots)', n*slots + height_id(:), 1, slots, nvars);

    % Group each device's candidate spots at the same station and height.
    % These inequalities also prevent the LP relaxation from splitting one
    % device across partially open spots to dilute its time contribution.
    option_count = n*m*Z;
    option_rows = device_rows + n*repelem(height_id(:)-1, n);
    rows = (1:option_count)';
    requires_open = sparse(option_rows, x(:), 1, option_count, nvars) ...
        - sparse(rows, repelem(y(:), n), 1, option_count, nvars);
    excess = max(0, Cache.E_matrix(station,:)' ./ (3600*power) ...
        - reshape(Scenario.T_th(station),1,[]));
    duration = sparse(option_rows, x(:), excess(:), option_count, nvars) ...
        - sparse(rows, repelem(overtime(:), n), 1, option_count, nvars);

    x0 = zeros(nvars,1);
    for j = 1:m
        grp = find(incumbent.assignment(:,1) == j);
        if isempty(grp)
            continue;
        end
        z = incumbent.assignment(grp(1),2);
        grp = sort_desc_by_demand(Cache, grp, j);
        chosen = find(height_id == heights(j,z), numel(grp));
        ix = sub2ind(size(x), grp(:), chosen(:));
        x0(ix) = 1;
        x0(y(j,z)) = 1;
        x0(overtime(heights(j,z))) = max(excess(ix));
    end
    opts = optimoptions('intlinprog', 'Display', 'off', ...
        'MaxTime', Config.opt_max_time, 'RelativeGapTolerance', 0, ...
        'AbsoluteGapTolerance', 1e-7);
    [solution, objective, flag, output] = intlinprog(f, 1:n*slots+m*Z, ...
        [open; occupied; requires_open; duration], ...
        [ones(m,1); zeros(slots+2*option_count,1)], ...
        Aeq, ones(n,1), zeros(nvars,1), ub, x0, opts);

    res = incumbent;
    info.exit_flag = flag;
    info.lower_bound = 0; % Valid for the experiment's nonnegative prices.
    info.proven = false;
    if ~isempty(solution) && any(flag == [1, 2])
        [devices, chosen] = find(reshape(solution(x(:)), size(x)) > 0.5);
        assert(numel(devices) == n && numel(unique(devices)) == n, ...
            'MILP did not assign each device exactly once.');
        assignment = zeros(n,2);
        assignment(devices,:) = [reshape(station(chosen),[],1), ...
            reshape(ceil(height_id(chosen)/m),[],1)];
        [cost, ~] = system_cost(Cache, Config, Scenario, assignment);
        tolerance = 1e-6 * max(1, cost);
        assert(cost <= objective + tolerance, 'MILP cost failed shared cost validation.');
        if cost <= res.total_cost
            res.assignment = assignment;
            res.total_cost = cost;
        end
        if isfield(output, 'absolutegap') && ~isempty(output.absolutegap) && isfinite(output.absolutegap)
            info.lower_bound = max(0, min(res.total_cost, objective - output.absolutegap));
            info.proven = flag == 1 && res.total_cost - info.lower_bound <= tolerance;
        end
    elseif flag < 0 && flag ~= -1
        error('MILP failed (exit flag %d): %s', flag, output.message);
    end
end


function [res, info] = run_group_MILP(Cache, Config, Scenario, incumbent)
    % Each binary selects one feasible nonempty group at one station.
    % For that group, keep its cheapest height and sorted slot assignment.
    n = Config.num_MRSDs;
    m = Config.num_chargers;
    bits = 2.^(0:n-1);
    membership = logical(bitget(repmat(uint32((1:2^n-1)'), 1, n), repmat(1:n,2^n-1,1)));
    counts = sum(membership,2);
    costs = cell(m,1);
    groups = cell(m,1);
    heights = cell(m,1);
    initial = zeros(m,1);
    station_costs = zeros(2^n,m);
    station_heights = zeros(2^n-1,m);
    for j = 1:m
        order = Cache.U_desc_by_j{j};
        members = membership(:,order);
        ranks = max(1,cumsum(members,2));
        demand = Cache.E_matrix(j,order);
        best = inf(size(counts));
        chosen = zeros(size(counts));
        for z = 1:Config.height_levels
            p = Config.layer_powers{z}(:);
            seconds = members .* demand ./ p(min(ranks,numel(p)));
            cost = Scenario.A_j(j) + Scenario.a_j(j) * ...
                max(0,max(seconds,[],2)/3600 - Scenario.T_th(j));
            better = counts <= capacity_of(z,Config) & cost < best;
            best(better) = cost(better);
            chosen(better) = z;
        end
        station_costs(2:end,j) = best;
        station_heights(:,j) = chosen;
    end
    if m == 4
        [res,info] = run_pair_MILP(Cache,Config,Scenario,incumbent,station_costs,station_heights,membership);
        return;
    end
    keep = station_costs <= incumbent.total_cost + 1e-8;
    warm_masks = zeros(m,1);
    for j = 1:m
        warm_masks(j) = sum(bits(incumbent.assignment(:,1)'==j));
    end
    for j = 1:m
        candidates = keep(2:end,j);
        costs{j} = station_costs(find(candidates)+1,j);
        groups{j} = membership(candidates,:)';
        heights{j} = station_heights(candidates,j);
        incumbent_mask = warm_masks(j);
        if incumbent_mask > 0
            assert(candidates(incumbent_mask),'HCSA group missing from MILP.');
            initial(j) = nnz(candidates(1:incumbent_mask));
        end
    end
    f = vertcat(costs{:});
    Aeq = sparse(double(horzcat(groups{:})));
    width = cellfun(@numel,costs);
    offsets = [0; cumsum(width)];
    stations = repelem((1:m)',width);
    A = sparse(stations,(1:numel(f))',1,m,numel(f));
    x0 = zeros(numel(f),1);
    active = initial > 0;
    x0(offsets(find(active))+initial(active)) = 1;
    opts = optimoptions('intlinprog','Display','off','MaxTime',Config.opt_max_time, ...
        'RelativeGapTolerance',0,'AbsoluteGapTolerance',1e-7);
    [solution, objective, flag, output] = intlinprog(f,1:numel(f),A,ones(m,1), ...
        Aeq,ones(n,1),zeros(size(f)),ones(size(f)),x0,opts);
    res = incumbent;
    info.exit_flag = flag;
    info.lower_bound = 0;
    info.proven = false;
    if ~isempty(solution) && any(flag == [1,2])
        all_heights = vertcat(heights{:});
        assignment = zeros(n,2);
        for k = find(solution > 0.5)'
            members = logical(Aeq(:,k));
            assert(~any(assignment(members,1)), 'MILP selected overlapping groups.');
            assignment(members,1) = stations(k);
            assignment(members,2) = all_heights(k);
        end
        assert(all(assignment(:,1) > 0), 'MILP returned an incomplete assignment.');
        [cost, ~] = system_cost(Cache,Config,Scenario,assignment);
        tolerance = 1e-6 * max(1,cost);
        assert(abs(cost-objective) <= tolerance, 'MILP cost failed shared cost validation.');
        if cost <= res.total_cost
            res.assignment = assignment;
            res.total_cost = cost;
        end
        if isfield(output,'absolutegap') && ~isempty(output.absolutegap) && isfinite(output.absolutegap)
            info.lower_bound = max(0,min(res.total_cost,objective-output.absolutegap));
            info.proven = flag == 1 && res.total_cost-info.lower_bound <= tolerance;
        end
    elseif flag < 0 && flag ~= -1
        error('MILP failed (exit flag %d): %s',flag,output.message);
    end
end



function [res, info] = run_pair_MILP(Cache, Config, Scenario, incumbent, station_costs, station_heights, membership)
    % A configuration assigns one subset to a pair of stations. Use the
    % cheapest internal split and require complementary pair configurations.
    pair_cost = station_pair_costs(station_costs);
    rows = size(pair_cost,1);
    complement = (rows:-1:1)';
    candidates = find(pair_cost(:,1)+pair_cost(complement,2) <= incumbent.total_cost+1e-7);
    assert(~isempty(candidates), 'No feasible station-pair configuration.');
    k = numel(candidates);
    objective_coeff = [pair_cost(candidates,1); pair_cost(rows+1-candidates,2)];
    Aeq = [sparse(ones(1,k)), sparse(1,k); speye(k), -speye(k)];
    opts = optimoptions('intlinprog','Display','off','MaxTime',Config.opt_max_time, ...
        'RelativeGapTolerance',0,'AbsoluteGapTolerance',1e-7);
    [solution,objective,flag,output] = intlinprog(objective_coeff,1:2*k, ...
        [],[],Aeq,[1;zeros(k,1)],zeros(2*k,1),ones(2*k,1),opts);
    res = incumbent;
    info = struct('exit_flag',flag,'lower_bound',0,'proven',false);
    if isempty(solution) || ~any(flag == [1,2])
        if flag < 0 && flag ~= -1
            error('MILP failed (exit flag %d): %s',flag,output.message);
        end
        return;
    end
    split = find(solution(1:k)>0.5);
    assert(isscalar(split) && solution(k+split)>0.5, 'MILP selected invalid pair configurations.');
    pair_masks = [candidates(split)-1, rows-candidates(split)];
    assignment = zeros(Config.num_MRSDs,2);
    for pair = 1:2
        j = 2*pair-1;
        mask = pair_masks(pair);
        left = 0;
        for bit = find(bitand(mask,2.^(0:Config.num_MRSDs-1)))
            left = [left; left+2^(bit-1)]; %#ok<AGROW>
        end
        right = mask-left;
        [~,best] = min(station_costs(left+1,j)+station_costs(right+1,j+1));
        masks = [left(best),right(best)];
        for side = 1:2
            if masks(side)>0
                members = membership(masks(side),:);
                assignment(members,1) = j+side-1;
                assignment(members,2) = station_heights(masks(side),j+side-1);
            end
        end
    end
    [cost,~] = system_cost(Cache,Config,Scenario,assignment);
    tolerance = 1e-6*max(1,cost);
    assert(abs(cost-objective)<=tolerance, 'MILP cost failed shared cost validation.');
    if cost <= res.total_cost
        res.assignment = assignment;
        res.total_cost = cost;
    end
    if isfield(output,'absolutegap') && ~isempty(output.absolutegap) && isfinite(output.absolutegap)
        info.lower_bound = max(0,min(res.total_cost,objective-output.absolutegap));
        info.proven = flag == 1 && res.total_cost-info.lower_bound <= tolerance;
    end
end

function min_cost = station_pair_costs(station_costs)
    num_masks = size(station_costs,1);
    n = round(log2(num_masks));
    min_cost = inf(num_masks,2);
    % Split ternary station-pair assignments into high and low device bits.
    % Each block has a common high union and a small low-union accumulator.
    low_n = min(n,10);
    block_size = 2^low_n;
    [left_low,right_low] = pair_partition_masks(low_n);
    [left_high,right_high] = pair_partition_masks(n-low_n);
    low_union = left_low + right_low + 1;
    for block = 1:numel(left_high)
        left = left_high(block)*block_size + left_low + 1;
        right = right_high(block)*block_size + right_low + 1;
        offset = (left_high(block)+right_high(block))*block_size;
        group_rows = offset+(1:block_size);
        for pair = 1:2
            j = 2*pair-1;
            total = station_costs(left,j) + station_costs(right,j+1);
            best = accumarray(low_union,total,[block_size,1],@min,Inf);
            min_cost(group_rows,pair) = min(min_cost(group_rows,pair),best);
        end
    end

end

function [left,right] = pair_partition_masks(n)
    codes = (0:3^n-1)';
    digits = mod(floor(codes ./ 3.^(0:n-1)),3);
    bits = 2.^(0:n-1)';
    left = (digits == 1)*bits;
    right = (digits == 2)*bits;
end

function report_milp(Options, n, Config, raw, crosscheck)
    HCSA_Cost = raw.costs(:,1);
    MILP_UpperBound = raw.costs(:,end);
    LowerBound = cellfun(@(entry) entry.lower_bound, raw.solver);
    ExitFlag = cellfun(@(entry) entry.exit_flag, raw.solver);
    ProvenOptimal = cellfun(@(entry) entry.proven, raw.solver);
    RuntimeSeconds = raw.times(:,end);
    HCSA_TimeSeconds = raw.times(:,1);
    SolverGapPercent = 100*(MILP_UpperBound-LowerBound)./max(eps,MILP_UpperBound);
    HCSA_GapToBoundPercent = inf(size(LowerBound));
    positive = LowerBound > 0;
    HCSA_GapToBoundPercent(positive) = ...
        100*(HCSA_Cost(positive)-LowerBound(positive))./LowerBound(positive);
    T = table(raw.seeds, HCSA_Cost, MILP_UpperBound, LowerBound, SolverGapPercent, ...
        HCSA_GapToBoundPercent, ProvenOptimal, ExitFlag, RuntimeSeconds, HCSA_TimeSeconds, ...
        'VariableNames', {'Seed','HCSA_Cost','MILP_UpperBound','LowerBound', ...
        'SolverGapPercent','HCSA_GapToBoundPercent','ProvenOptimal','ExitFlag','RuntimeSeconds','HCSA_TimeSeconds'});
    if crosscheck
        T.EnumerationCost = raw.costs(:,2);
        assert(all(ProvenOptimal & abs(MILP_UpperBound - T.EnumerationCost) ...
            <= 1e-6*max(1,T.EnumerationCost)), 'MILP and exhaustive OPT did not agree.');
    end
    if isfield(Options, 'OutputDir')
        if ~isfolder(Options.OutputDir), mkdir(Options.OutputDir); end
        writetable(T, fullfile(Options.OutputDir, sprintf('milp_n%d.csv', n)));
    end
    fprintf('MILP n=%d: %d/%d proven, mean upper bound %.4f, mean lower bound %.4f.\n', ...
        n, nnz(ProvenOptimal), Config.num_simulations, mean(MILP_UpperBound), mean(LowerBound));
end

function res = run_OPT(Cache, Config, Scenario)
    % Exhaustively enumerate all station assignments. For each assignment,
    % independently choose the lowest-cost feasible height at each station.
    n = Config.num_MRSDs;
    m = Config.num_chargers;
    if n > 9
        error('Exhaustive OPT is limited to n <= 9.');
    end
    % Cache each station/subset cost once, then enumerate station
    % assignments in batches in the same order as the scalar enumeration.
    bits = 2.^(0:n-1);
    subset_cost = inf(2^n, m);
    subset_height = zeros(2^n, m);
    subset_cost(1,:) = 0;
    for j = 1:m
        for mask = 1:2^n-1
            grp = sort_desc_by_demand(Cache, find(bitand(mask, bits)), j);
            for z = 1:Config.height_levels
                if numel(grp) > capacity_of(z, Config)
                    continue;
                end
                metrics = group_metrics(Cache, Scenario, grp, j, z, Config);
                if metrics.cost < subset_cost(mask+1,j)
                    subset_cost(mask+1,j) = metrics.cost;
                    subset_height(mask+1,j) = z;
                end
            end
        end
    end

    best_cost = inf;
    best_assignment = zeros(n, 2);
    batch_size = 32768;
    for first = 0:batch_size:m^n-1
        codes = (first:min(first+batch_size-1, m^n-1))';
        station_ids = mod(floor(codes ./ m.^(0:n-1)), m) + 1;
        total = zeros(numel(codes), 1);
        for j = 1:m
            masks = (station_ids == j) * bits';
            total = total + subset_cost(masks+1,j);
        end
        [batch_cost, best_row] = min(total);
        if batch_cost < best_cost
            best_cost = batch_cost;
            stations = station_ids(best_row,:);
            for j = 1:m
                grp = stations == j;
                if any(grp)
                    best_assignment(grp,1) = j;
                    best_assignment(grp,2) = subset_height(sum(bits(grp))+1,j);
                end
            end
        end
    end
    if isinf(best_cost)
        error('Exact solver found no feasible assignment.');
    end
    [checked_cost, ~] = system_cost(Cache, Config, Scenario, best_assignment);
    if abs(checked_cost - best_cost) > 1e-8 * max(1, best_cost)
        error('Exact solver cost does not match the shared cost function.');
    end
    res.total_cost = best_cost;
    res.assignment = best_assignment;
    res.Scenario = Scenario;
end

% =========================================================================
% Local function: print_exp2_block  (numeric x-axis)
%   Prints Y-axis for each algorithm, then for each non-HCSA baseline
%   computes the HCSA advantage in percent across all X points, and
%   finally averages the 4 per-baseline advantage vectors.
% =========================================================================
function print_exp2_block(x_name, x_values, results, algorithms)
    fprintf('X-axis (%s): [%s]\n', x_name, num2str(x_values));
    for k = 1:length(algorithms)
        fprintf('%s Y-axis: [%s]\n', algorithms{k}, num2str(results(:, k)', '%.2f '));
    end

    idx_hcsa = find(strcmp(algorithms, 'HCSA'), 1);
    if isempty(idx_hcsa)
        return;
    end
    baselines = setdiff(algorithms, 'HCSA');

    fprintf('--- HCSA advantage vs each baseline (positive = HCSA cheaper) ---\n');
    advantage_means = zeros(1, length(baselines));
    for b = 1:length(baselines)
        idx_b = find(strcmp(algorithms, baselines{b}), 1);
        valid = (results(:, idx_b) > 0) & (results(:, idx_hcsa) > 0) & isfinite(results(:, idx_b)) & isfinite(results(:, idx_hcsa));
        adv = nan(size(results, 1), 1);
        adv(valid) = (results(valid, idx_b) - results(valid, idx_hcsa)) ./ results(valid, idx_b) * 100;
        adv_str = sprintf('%.2f%% ', adv);
        fprintf('  vs %-6s : [%s] (mean = %.2f%%)\n', ...
            baselines{b}, adv_str, mean(adv(valid), 'omitnan'));
        advantage_means(b) = mean(adv(valid), 'omitnan');
    end
    overall_mean = mean(advantage_means);
    fprintf('>> Average HCSA advantage across the %d baselines over all %d %s points: %.2f%%.\n', ...
        length(baselines), length(x_values), x_name, overall_mean);
end

% =========================================================================
% Local function: print_exp2_block_labels  (string x-axis)
% =========================================================================
function print_exp2_block_labels(x_name, x_labels, results, algorithms)
    fprintf('X-axis (%s): [%s]\n', x_name, strjoin(x_labels, ', '));
    for k = 1:length(algorithms)
        fprintf('%s Y-axis: [%s]\n', algorithms{k}, num2str(results(:, k)', '%.2f '));
    end

    idx_hcsa = find(strcmp(algorithms, 'HCSA'), 1);
    if isempty(idx_hcsa)
        return;
    end
    baselines = setdiff(algorithms, 'HCSA');

    fprintf('--- HCSA advantage vs each baseline (positive = HCSA cheaper) ---\n');
    advantage_means = zeros(1, length(baselines));
    for b = 1:length(baselines)
        idx_b = find(strcmp(algorithms, baselines{b}), 1);
        valid = (results(:, idx_b) > 0) & (results(:, idx_hcsa) > 0) & isfinite(results(:, idx_b)) & isfinite(results(:, idx_hcsa));
        adv = nan(size(results, 1), 1);
        adv(valid) = (results(valid, idx_b) - results(valid, idx_hcsa)) ./ results(valid, idx_b) * 100;
        adv_str = sprintf('%.2f%% ', adv);
        fprintf('  vs %-6s : [%s] (mean = %.2f%%)\n', ...
            baselines{b}, adv_str, mean(adv(valid), 'omitnan'));
        advantage_means(b) = mean(adv(valid), 'omitnan');
    end
    overall_mean = mean(advantage_means);
    fprintf('>> Average HCSA advantage across the %d baselines over all %d %s points: %.2f%%.\n', ...
        length(baselines), length(x_labels), x_name, overall_mean);
end
