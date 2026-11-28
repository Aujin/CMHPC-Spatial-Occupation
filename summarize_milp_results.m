function summarize_milp_results(data_dir,n_range,runs)
% Aggregate the completed per-size MILP benchmarks.

N = n_range(:);
Instances = repmat(runs,size(N));
ProvenOptimal = zeros(size(N));
HCSA_Cost = zeros(size(N));
OPT_Cost = nan(size(N));
MILP_UpperBound = zeros(size(N));
MILP_LowerBound = zeros(size(N));
MeanSolverGapPercent = zeros(size(N));
MeanInstanceGapPercent = nan(size(N));
HCSA_TimeSeconds = zeros(size(N));
MILP_TimeSeconds = zeros(size(N));
for k = 1:numel(N)
    t = readtable(fullfile(data_dir,sprintf('milp_n%d.csv',N(k))));
    assert(isequal(t.Seed,(101:100+runs)'));
    assert(all(t.LowerBound <= t.MILP_UpperBound + 1e-7));
    assert(all(t.MILP_UpperBound <= t.HCSA_Cost + 1e-7));
    ProvenOptimal(k) = nnz(t.ProvenOptimal);
    HCSA_Cost(k) = mean(t.HCSA_Cost);
    HCSA_TimeSeconds(k) = mean(t.HCSA_TimeSeconds);
    MILP_UpperBound(k) = mean(t.MILP_UpperBound);
    MILP_LowerBound(k) = mean(t.LowerBound);
    MeanSolverGapPercent(k) = mean(t.SolverGapPercent);
    MILP_TimeSeconds(k) = mean(t.RuntimeSeconds);
    if ProvenOptimal(k) == runs
        OPT_Cost(k) = MILP_UpperBound(k);
        MeanInstanceGapPercent(k) = mean((t.HCSA_Cost-t.MILP_UpperBound)./t.MILP_UpperBound)*100;
    end
end
summary = table(N,Instances,ProvenOptimal,HCSA_Cost,OPT_Cost,MILP_UpperBound, ...
    MILP_LowerBound,MeanSolverGapPercent,MeanInstanceGapPercent,HCSA_TimeSeconds,MILP_TimeSeconds);
writetable(summary,fullfile(data_dir,'summary_exact.csv'));
disp(summary);
end
