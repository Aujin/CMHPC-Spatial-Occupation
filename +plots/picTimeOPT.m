function picTimeOPT(data_dir)
if nargin < 1
    data_dir = fullfile(fileparts(fileparts(mfilename('fullpath'))),'output','data');
end
T = readtable(fullfile(data_dir,'summary_exact.csv'));
x = T.N';
curves = semilogy(x,T.HCSA_TimeSeconds,'-dr',x,T.MILP_TimeSeconds,'--^k','LineWidth',1.5);
xlim([min(x)-0.2,max(x)+0.2]);
xticks(x);
set(gca,'FontSize',18);
legend(curves([2 1]),{'$\emph{OPT}$','$\emph{HCSA}$'},'Interpreter','latex','FontSize',12,'Box','off','Location','northwest');
xlabel('Number of MRSDs','FontSize',20,'FontName','Times New Roman');
ylabel('Running time ({\its})','FontSize',20,'FontName','Times New Roman');
end
