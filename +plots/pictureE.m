function pictureE(varargin)
[x, CSA_H, CSA_L, GBC_H, GBC_L, HCSA, HGBC] = plots.load_sensitivity_plot_data('energy', varargin{:});

% HGBC uses green square markers.
curves = plot(x, CSA_H, '--ok', x, CSA_L, '--^b', x, GBC_H, '-ok', ...
     x, GBC_L, '-^b', x, HCSA, '-dr', x, HGBC, '-sg', 'LineWidth', 1.5);
set(curves(end), 'Color', [0, 0.55, 0], 'MarkerFaceColor', 'none');


axis([1, 6, 800, 2000]);


set(gca, 'XTick', [1:1:6]);
set(gca, 'XTickLabel', {'[100,150]', '[150,200]', '[200,250]', ...
    '[250,300]', '[300,350]', '[350,400]'});
set(gca, 'YTick', [800:200:2000]);


ax = gca;
ax.XAxis.FontSize = 11;
ax.YAxis.FontSize = 18;


h = legend(curves([1 2 3 4 6 5]), '{\itCSA-H}', '{\itCSA-L}', '{\itGBC-H}', '{\itGBC-L}', '{\itHGBC}', '{\itHCSA}');
set(h, 'fontsize', 14, 'fontName', 'Times New Roman', 'box', 'off');


xlabel('Energy requirement demand', 'FontSize', 18, 'fontName', 'Times New Roman');
ylabel({'Total charging cost'}, 'FontSize', 20, 'fontName', 'Times New Roman');
end
