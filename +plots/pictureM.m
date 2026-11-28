function pictureM(varargin)
[x, CSA_H, CSA_L, GBC_H, GBC_L, HCSA, HGBC] = plots.load_sensitivity_plot_data('m', varargin{:});

% HGBC uses green square markers.
curves = plot(x, CSA_H, '--ok', x, CSA_L, '--^b', x, GBC_H, '-ok', ...
     x, GBC_L, '-^b', x, HCSA, '-dr', x, HGBC, '-sg', 'LineWidth', 1.5);
set(curves(end), 'Color', [0, 0.55, 0], 'MarkerFaceColor', 'none');


axis([26, 36, 600, 1800]);
set(gca, 'XTick', [26:2:36], 'FontSize', 18);
set(gca, 'YTick', [600:200:1800], 'FontSize', 18);


h = legend(curves([1 2 3 4 6 5]), '{\itCSA-H}', '{\itCSA-L}', '{\itGBC-H}', '{\itGBC-L}', '{\itHGBC}', '{\itHCSA}');
set(h, 'fontsize', 14, 'fontName', 'Times New Roman', 'box', 'off');


xlabel('Number of charging stations', 'FontSize', 20, 'fontName', 'Times New Roman');
ylabel({'Total charging cost'}, 'FontSize', 20, 'fontName', 'Times New Roman');
end
