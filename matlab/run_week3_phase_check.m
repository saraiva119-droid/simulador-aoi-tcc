function report = run_week3_phase_check(outdir)
%RUN_WEEK3_PHASE_CHECK Confere C1 com phiB = 0,499; 0,500; 0,501 I.
% Seis execucoes curtas, baseadas nos horarios derivados manualmente no
% caderno da semana 2. Nao executa a grade nem estima sua sensibilidade.
% No caso -delta, fimP=4500 perde a oportunidade B=4499: a segunda entrega
% passa para 5599. No caso +delta, a entrega passa apenas para 4601.
if nargin < 1, outdir = ''; end
execution = aoi_provenance();
outdir = aoi_prepare_output_dir(outdir,'faseB');
aoi_write_json(fullfile(outdir,'proveniencia.json'),execution);
runtime = execution.runtime;
phases = int64([499 500 501]);
delivery_times = int64([2599 5599 7599;2600 4600 7600;2601 4601 7601]);
checks = 0; failures = {}; cases = {};
tic;
for k=1:numel(phases)
    pair = struct();
    for policy={'FIFO','SUB'}
        pol=policy{1};
        cfg=aoi_default_config();
        cfg.TA_tick=int64(1250);cfg.TB_tick=int64(1000);cfg.p_tick=int64(2200);
        cfg.tauA_tick=int64(100);cfg.tauB_tick=int64(100);cfg.phiA_tick=int64(0);
        cfg.phiB_tick=phases(k);cfg.t0_tick=int64(3000);cfg.t1_tick=int64(8000);
        cfg.policy=pol;cfg.record_trace=false;cfg.trace_until_tick=int64(0);
        generations=int64([0;1000;2000]);
        if strcmp(pol,'SUB'), generations(3)=int64(3000); end
        wanted=[delivery_times(k,:)',generations];
        label=sprintf('C1 phiB=%d ticks %s',phases(k),pol);
        checks=checks+1;
        try
            r=aoi_simulate(cfg);
            r.execution=execution;
            r.pair_id=sprintf('C1_phiB_%d',phases(k));
            r.run_id=[r.pair_id '_' pol];
            pair.(pol)=r;
            passed=isequal(r.deliveries.C,wanted);
            cases{end+1}=struct('label',label,'phiB_tick',phases(k),'policy',pol, ...
                'expected_deliveries_C',wanted,'actual_deliveries_C',r.deliveries.C, ...
                'passed',passed);
            if ~passed, failures{end+1}=[label ': entregas divergentes']; end
        catch err
            failures{end+1}=[label ': ' err.message];
            cases{end+1}=struct('label',label,'phiB_tick',phases(k),'policy',pol, ...
                'expected_deliveries_C',wanted,'passed',false,'error',err.message);
        end
    end
    checks=checks+1;
    try
        aoi_compare_policies(pair.FIFO,pair.SUB);
    catch err
        failures{end+1}=sprintf('C1 phiB=%d ticks comparacao: %s',phases(k),err.message);
    end
end
report=struct('schema_version',2,'runtime',runtime,'executed_at',execution.executed_at, ...
    'execution',execution,'output_directory',outdir, ...
    'description','C1 com fase de B perturbada em menos/mais um tick', ...
    'simulation_runs',6,'checks',checks,'cases',{cases},'failures',{failures}, ...
    'passed',isempty(failures),'elapsed_seconds',toc);
aoi_write_json(fullfile(outdir,'verificacao_faseB_semana3.json'),report);
fprintf('Fase B: %d conferencias; %d falhas | %s\n',checks,numel(failures),runtime);
if ~isempty(failures)
    for k=1:numel(failures),fprintf(2,'FALHA: %s\n',failures{k});end
    error('aoi:PhaseVerificationFailed','Conferencia de fase B reprovada. Consulte o JSON.');
end
end
