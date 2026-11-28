function run_OPT_experiment(n_range, runs, max_time, data_dir)
% Run the official HCSA/MILP comparison, saving each size as it completes.
here = fileparts(mfilename('fullpath'));
default_dir = fullfile(here,'output','data');
if nargin < 1, n_range = 13:18; end
if nargin < 2, runs = 100; end
if nargin < 3, max_time = 60; end
if nargin < 4, data_dir = default_dir; end
saved = load(fullfile(here,'experiment_config.mat'),'Config');
Config = saved.Config;
Options = struct();
Config.seed_start = 101;
Config.sim_cnt_exp3 = runs;
Options.Exp1 = false;
Options.Exp2 = false;
Options.Exp3 = true;
Options.OptMethod = 'milp';
Options.OptChargers = 4;
Options.OptNRange = n_range;
Options.OptMaxTime = max_time;
Options.OutputDir = data_dir;
if strcmp(data_dir, default_dir)
    Options.LogDir = fullfile(here, 'output', 'logs');
    Options.FigureDir = fullfile(here, 'output', 'figures');
end
if ~isfolder(data_dir), mkdir(data_dir); end
status = run_experiments(Config,Options);
assert(status.Exp3_has_output);

summarize_milp_results(data_dir,n_range,runs);
end
