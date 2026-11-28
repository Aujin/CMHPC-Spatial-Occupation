function [x, CSA_H, CSA_L, GBC_H, GBC_L, HCSA, HGBC] = load_sensitivity_plot_data(prefix, data_dir)
% Read the original per-run CSV files and plot each algorithm's mean cost.
if nargin < 2
    data_dir = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'output', 'data');
end
files = dir(fullfile(data_dir, sprintf('sensitivity_%s_*.csv', prefix)));
assert(~isempty(files), 'No sensitivity CSV files found for %s.', prefix);

x = zeros(1, numel(files));
for i = 1:numel(files)
    suffix = erase(erase(files(i).name, sprintf('sensitivity_%s_', prefix)), '.csv');
    x(i) = str2double(suffix);
end
assert(all(isfinite(x)) && numel(unique(x)) == numel(x), ...
    'Invalid or duplicate sensitivity CSV names for %s.', prefix);
x = sort(x);

algorithms = {'CSA-H', 'CSA-L', 'GBC-H', 'GBC-L', 'HCSA', 'HGBC'};
costs = zeros(numel(algorithms), numel(x));
for i = 1:numel(x)
    file = fullfile(data_dir, sprintf('sensitivity_%s_%d.csv', prefix, x(i)));
    T = readtable(file);
    assert(all(ismember({'Algorithm', 'Cost'}, T.Properties.VariableNames)), ...
        'Missing Algorithm or Cost column: %s', file);
    for j = 1:numel(algorithms)
        rows = strcmp(string(T.Algorithm), algorithms{j});
        assert(any(rows), 'Missing %s results in %s', algorithms{j}, file);
        values = double(T.Cost(rows));
        assert(all(isfinite(values)), 'Non-finite costs in %s', file);
        costs(j, i) = mean(values);
    end
end
CSA_H = costs(1, :);
CSA_L = costs(2, :);
GBC_H = costs(3, :);
GBC_L = costs(4, :);
HCSA = costs(5, :);
HGBC = costs(6, :);
end
