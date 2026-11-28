function run_paper_figures(data_dir, out)
% Regenerate the seven paper figures from the experiment CSV files.
root = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'output');
if nargin < 1, data_dir = fullfile(root, 'data'); end
if nargin < 2, out = fullfile(root, 'figures'); end
if ~isfolder(out), mkdir(out); end
plot_functions = {@plots.pictureN, @plots.pictureM, @plots.pictureE, @plots.pictureB, @plots.pictureA, ...
    @plots.pictureSOPTN, @plots.picTimeOPT};
names = {'picN', 'picM', 'picE', 'picB', 'picA', 'picExactCost', 'picExactTime'};
clear_generated_files(out, [strcat(names, '.eps'), strcat(names, '.png'), strcat(names, '.fig')]);
for k = 1:numel(plot_functions)
    fig = figure('Visible', 'off', 'Color', 'white', 'Position', [100 100 640 480]);
    cleanup = onCleanup(@() close(fig));
    plot_functions{k}(data_dir);
    ax = gca;
    lines = findobj(ax, 'Type', 'line');
    if k <= 5
        expected = 6;
    elseif k == 6
        summary = readtable(fullfile(data_dir,'summary_exact.csv'));
        expected = 2 + any(summary.ProvenOptimal < summary.Instances);
    else
        expected = 2;
    end
    assert(numel(lines) == expected, 'Unexpected curve count for %s.', names{k});
    limits = ylim(ax);
    if k <= 5
        green = findobj(lines, 'Marker', 'square', 'Color', [0, 0.55, 0]);
        assert(isscalar(green), 'Missing green HGBC series in %s.', names{k});
        values = [lines.YData];
        if min(values) < limits(1) || max(values) > limits(2)
            ticks = yticks(ax);
            step = ticks(2) - ticks(1);
            limits = [min(limits(1), floor(min(values)/step)*step), ...
                max(limits(2), ceil(max(values)/step)*step)];
            ylim(ax, limits);
            yticks(ax, ticks(1)-ceil((ticks(1)-limits(1))/step)*step:step:limits(2));
        end
    end
    for line = lines(:)'
        assert(all(isfinite(line.YData)) && all(line.YData >= limits(1) & line.YData <= limits(2)), ...
            'Invalid or clipped plot data in %s.', names{k});
    end
    drawnow;
    dest = fullfile(out, names{k});
    exportgraphics(fig, [dest '.png'], 'Resolution', 300);
    print(fig, [dest '.eps'], '-depsc', '-painters');
    fig.Visible = 'on';
    savefig(fig, [dest '.fig']);
    fprintf('Exported %s (%d curves).\n', names{k}, expected);
    clear cleanup;
end
end
