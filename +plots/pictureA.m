function pictureA(varargin)
[x, CSA_H, CSA_L, GBC_H, GBC_L, HCSA, HGBC] = plots.load_sensitivity_plot_data('base', varargin{:});

% HGBC uses green square markers.
curves = plot(x, CSA_H, '--ok', x, CSA_L, '--^b', x, GBC_H, '-ok', ...
     x, GBC_L, '-^b', x, HCSA, '-dr', x, HGBC, '-sg', 'LineWidth', 1.5);
set(curves(end), 'Color', [0, 0.55, 0], 'MarkerFaceColor', 'none');



axis([1, 6, 1000, 2200]);


set(gca, 'XTick', [1:1:6]);
set(gca, 'XTickLabel', {'[15,20]', '[20,25]', '[25,30]', ...
    '[30,35]', '[35,40]', '[40,45]'});
set(gca, 'YTick', [1000:200:2200]);


ax = gca;
ax.XAxis.FontSize = 13.5;
ax.YAxis.FontSize = 15;


h = legend(curves([1 2 3 4 6 5]), '{\itCSA-H}', '{\itCSA-L}', '{\itGBC-H}', '{\itGBC-L}', '{\itHGBC}', '{\itHCSA}');
set(h, 'fontsize', 14, 'fontName', 'Times New Roman', 'box', 'off');


xlabel('Base fee', 'FontSize', 18, 'fontName', 'Times New Roman');
ylabel({'Total charging cost'}, 'FontSize', 20, 'fontName', 'Times New Roman');
end
