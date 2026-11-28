function run_all_experiments()
% Start a fresh full experiment and regenerate all seven paper figures.
here = fileparts(mfilename('fullpath'));
saved = load(fullfile(here, 'experiment_config.mat'), 'Config');
Config = saved.Config;
Config.seed_start = 101;
Config.sim_cnt_exp1 = 100;
Config.sim_cnt_exp2 = 100;
Config.sim_cnt_exp3 = 100;

output = fullfile(here, 'output');
Options = struct('Exp1', true, 'Exp2', true, 'Exp3', true, ...
    'IncludeHGBC', true, 'OptMethod', 'milp', 'OptChargers', 4, ...
    'OptNRange', 13:18, 'OptMaxTime', 60, ...
    'OutputDir', fullfile(output, 'data'), ...
    'LogDir', fullfile(output, 'logs'), ...
    'FigureDir', fullfile(output, 'figures'));
clear_generated_files(Options.OutputDir, {'*'});
clear_generated_files(Options.LogDir, {'*'});
clear_generated_files(Options.FigureDir, {'*'});

status = run_experiments(Config, Options);
assert(status.Exp1_has_output && status.Exp2_has_output && status.Exp3_has_output);
summarize_milp_results(Options.OutputDir, Options.OptNRange, Config.sim_cnt_exp3);
plots.run_paper_figures(Options.OutputDir, Options.FigureDir);
end
