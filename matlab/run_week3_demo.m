function pair = run_week3_demo(outdir)
% RUN_WEEK3_DEMO Executa e exporta o caso integrado V7 nas duas politicas.
% O objetivo e inspecionar a implementacao; a grade principal pertence a semana 5.
if nargin<1,outdir='';end
execution=aoi_provenance();
outdir=aoi_prepare_output_dir(outdir,'demo_V7');
aoi_write_json(fullfile(outdir,'proveniencia.json'),execution);
cfg=aoi_default_config();
cfg.t0_tick=3000;cfg.t1_tick=9600;cfg.L_tick=[4000 6000];
cfg.record_trace=true;cfg.trace_until_tick=9600;
pair=struct();
for p={'FIFO','SUB'}
    policy=p{1};cfg.policy=policy;
    r=aoi_simulate(cfg);
    r.execution=execution;r.pair_id='V7';r.run_id=['V7_' policy];
    pair.(policy)=r;
    aoi_export_run(r,fullfile(outdir,policy),['V7_' policy]);
    fprintf('%s: media %.9f I; pico %.9f I; E(4I) %.9f; E(6I) %.9f\n', ...
        policy,r.metrics.C.mean_I,r.metrics.C.peak_mean_I,r.metrics.C.E(1),r.metrics.C.E(2));
end
comparison=aoi_compare_policies(pair.FIFO,pair.SUB);
report=struct('schema_version',1,'execution',execution,'pair_id','V7', ...
    'output_directory',outdir,'passed',true,'comparison',comparison, ...
    'FIFO_metrics',pair.FIFO.metrics.C,'SUB_metrics',pair.SUB.metrics.C);
aoi_write_json(fullfile(outdir,'verificacao_demo_V7.json'),report);
fprintf('Ganho da media: %.9f I\n',pair.FIFO.metrics.C.mean_I-pair.SUB.metrics.C.mean_I);
end
