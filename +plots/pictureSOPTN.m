function pictureSOPTN(data_dir)
if nargin < 1
    data_dir = fullfile(fileparts(fileparts(mfilename('fullpath'))),'output','data');
end
T = readtable(fullfile(data_dir,'summary_exact.csv'));
x = T.N';
if all(T.ProvenOptimal == T.Instances)
    curves = plot(x,T.HCSA_Cost,'-dr',x,T.OPT_Cost,'--^k','LineWidth',1.5);
    labels = {'$\emph{OPT}$','$\emph{HCSA}$'};
else
    curves = plot(x,T.HCSA_Cost,'-dr',x,T.MILP_UpperBound,'--^k', ...
        x,T.MILP_LowerBound,':vk','LineWidth',1.5);
    labels = {'OPT upper bound','OPT lower bound','$\emph{HCSA}$'};
end
xlim([min(x)-0.2,max(x)+0.2]);
xticks(x);
set(gca,'FontSize',18);
legend(curves([2:end 1]),labels,'Interpreter','latex','FontSize',12,'Box','off','Location','northwest');
xlabel('Number of MRSDs','FontSize',20,'FontName','Times New Roman');
ylabel('Total charging cost','FontSize',20,'FontName','Times New Roman');
end
