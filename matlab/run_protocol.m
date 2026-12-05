function report = run_protocol(mode, outdir)
%RUN_PROTOCOL Plano ou executor explicito do protocolo experimental.
% run_protocol() / run_protocol('plan'): somente planeja; nao cria arquivos.
% run_protocol('selftest',outdir): 3 pares curtos [20,40] I para integracao.
% run_protocol('integration',outdir): 6 pares curtos, inclui p/fase/horizonte.
% run_protocol('pilot',outdir): somente os 10 pares declarados em CSV/JSON.
% run_protocol('full',outdir): campanha futura de 554+2K execucoes.
% Nunca e chamado automaticamente pelo lancador dos testes da semana 3.
if nargin < 1 || isempty(mode), mode = 'plan'; end
if nargin < 2, outdir = ''; end
if ~ischar(mode) || ~any(strcmp(mode,{'plan','selftest','integration','pilot','full'}))
    error('aoi:ProtocolMode','Use plan, selftest, integration, pilot ou full.');
end
plan = aoi_protocol_plan();
if strcmp(mode,'plan')
    report = plan;
    fprintf('PLANEJADO: 90 configuracoes; 554+2K execucoes; K ainda nao medido.\n');
    return;
end
% O piloto e rejeitado antes de criar qualquer pasta se os documentos divergem.
pilot_validation = struct();
if strcmp(mode,'pilot'), [pilot_tasks,pilot_validation] = aoi_pilot_plan(); end
outdir = aoi_prepare_output_dir(outdir,['protocol_' mode]);
if strcmp(mode,'pilot')
    configroot=fileparts(fileparts(mfilename('fullpath')));
    inputs=fullfile(outdir,'pilot_inputs'); mkdir(inputs);
    copyfile(fullfile(configroot,'protocolo_piloto','configuracoes_piloto.csv'),fullfile(inputs,'configuracoes_piloto.csv'));
    copyfile(fullfile(configroot,'protocolo_piloto','plano_piloto.json'),fullfile(inputs,'plano_piloto.json'));
    verify_pilot_inputs(pilot_validation,inputs);
end
meta = aoi_provenance();
report = struct('mode',mode,'status','running','output_dir',outdir, ...
    'execution',meta,'executed_pairs',0,'executed_runs',0,'K',NaN, ...
    'total_formula','554 + 2*K','full_grid_executed',false, ...
    'scope','','conditional_base_ids',{{}},'pairs',struct([]), ...
    'scientific_pilot_executed',false,'pilot_validation',pilot_validation);
if strcmp(mode,'selftest')
    report.scope = ['Integration only: 3 representative pairs, window [20,40] I; ' ...
        'not a scientific pilot and not the main grid.'];
    tasks = selftest_tasks(plan);
    expected_runs = 6;
elseif strcmp(mode,'integration')
    report.scope = ['Short consolidation regression: baseline, p +/- 10 ticks, phase +/- 1 tick, ' ...
        'and extended short window. Not the scientific pilot or main grid.'];
    tasks = integration_tasks(plan); expected_runs = 12;
elseif strcmp(mode,'pilot')
    report.scope = 'Declared pilot only: 10 pairs / 20 runs; K not inferred; no conditional expansion.';
    tasks = pilot_tasks; expected_runs = 20;
else
    report.scope = 'Full protocol explicitly requested; scientific interpretation remains separate.';
    tasks = plan.fixed_pairs;
    expected_runs = NaN;
end
write_json(fullfile(outdir,'protocol_plan.json'),plan);
write_json(fullfile(outdir,'protocol_status.json'),report);
fprintf('%s: %s\n',upper(mode),report.scope);
summary_rows = cell(0,30);
exceed_rows = cell(0,9);
try
    % Baselines precede their perturbations. K is observed, never forced to 10.
    k = 1;
    while k <= numel(tasks)
        task = tasks(k);
        [rec,srows,erows] = execute_pair(task,outdir,meta);
        % MATLAB exige campos compativeis em atribuicoes indexadas.
        % O primeiro registro define o esquema da estrutura vazia.
        if isempty(report.pairs)
            report.pairs = rec;
        else
            report.pairs(end+1,1) = rec;
        end
        report.executed_pairs = report.executed_pairs+1;
        report.executed_runs = report.executed_runs+2;
        summary_rows = [summary_rows;srows]; %#ok<AGROW>
        exceed_rows = [exceed_rows;erows]; %#ok<AGROW>
        if strcmp(mode,'full') && strcmp(task.family,'baseline') && rec.PB_any
            report.conditional_base_ids{end+1} = task.base_id;
            c = task.cfg;
            c.phiB_tick = mod(c.phiB_tick-int64(1),c.TB_tick);
            q = task; q.cfg = c; q.family = 'phaseminus'; q.direction = -1;
            q.pair_id = [task.base_id '_phaseminus'];
            tasks(end+1,1) = q; %#ok<AGROW>
        end
        if strcmp(mode,'full') && k == 90
            report.K = numel(report.conditional_base_ids);
            counts = aoi_protocol_manifest(report.K);
            expected_runs = counts.total_runs;
        end
        % Checkpoint only in this execution's new directory.
        write_json(fullfile(outdir,'protocol_status.json'),report);
        fprintf('%s: par %d/%d concluido (%s).\n',mode,k,numel(tasks),task.pair_id);
        k = k+1;
    end
    if report.executed_runs ~= expected_runs
        error('aoi:ProtocolCount','Quantidade executada diverge do plano derivado de K.');
    end
    final_meta = aoi_provenance();
    require_same_sources(final_meta,meta);
    if strcmp(mode,'pilot')
        verify_pilot_inputs(pilot_validation,fullfile(configroot,'protocolo_piloto'));
        verify_pilot_inputs(pilot_validation,inputs);
    end
    report.execution_final = final_meta;
    report.sources_unchanged = true;
    report.expected_runs = expected_runs;
    report.range_expanded_pairs = sum([report.pairs.L_expanded]);
    report.status = 'passed';
    report.full_grid_executed = strcmp(mode,'full');
    report.scientific_pilot_executed = strcmp(mode,'pilot');
    consolidation_clock = tic;
    report.phase_seconds = 0;
    if strcmp(mode,'full')
        report.counts = aoi_protocol_manifest(report.K);
        report.counts.full_grid_executed = true;
        [sensitivity, horizon] = sensitivity_rows(report.pairs,plan);
        write_csv(fullfile(outdir,'sensitivity.csv'),sensitivity_header(),sensitivity);
        write_csv(fullfile(outdir,'horizon_comparison.csv'),horizon_header(),horizon);
    elseif strcmp(mode,'selftest')
        report.counts = struct('integration_pairs',3,'integration_runs',6);
        report.range_extension_exercised = report.range_expanded_pairs > 0;
        if ~report.range_extension_exercised
            error('aoi:RangeExtensionNotExercised','O teste de integracao nao exercitou ampliacao de L.');
        end
    else
        [sensitivity,horizon] = sensitivity_rows(report.pairs,plan);
        write_csv(fullfile(outdir,'sensitivity.csv'),sensitivity_header(),sensitivity);
        write_csv(fullfile(outdir,'horizon_comparison.csv'),horizon_header(),horizon);
        report.consolidation = struct('sensitivity_rows',size(sensitivity,1), ...
            'horizon_rows',size(horizon,1),'real_simulation_records',true);
        if strcmp(mode,'integration')
            factors = sensitivity(:,2);
            if ~any(strcmp(factors,'p')) || ~any(strcmp(factors,'phaseB')) || isempty(horizon)
                error('aoi:ConsolidationNotExercised','Faltam registros reais de p/fase/horizonte.');
            end
        elseif ~isempty(horizon)
            error('aoi:UnexpectedPilotHorizon','O piloto nao deve executar horizonte ampliado.');
        end
        report.counts = struct('pairs',report.executed_pairs,'runs',report.executed_runs);
    end
    % Mesma consolidacao de fase nos modos cientificos e na regressao curta.
    % Selftest nao tem perturbacoes de fase e nao executa este diagnostico.
    if ~strcmp(mode,'selftest')
        phase_clock = tic;
        report.phase_diagnostics = phase_diagnostics(report.pairs,outdir);
        report.phase_seconds = toc(phase_clock);
    end
    write_csv(fullfile(outdir,'summary.csv'),summary_header(),summary_rows);
    write_csv(fullfile(outdir,'exceedance.csv'), ...
        {'pair_id','base_id','family','policy','observation','L_tick','L_I','E','exceed_ticks'},exceed_rows);
    write_costs(outdir,report.pairs);
    report.consolidated_output_integrity = verify_csv_proofs(outdir);
    report.consolidation_seconds = toc(consolidation_clock);
    report.timing_definition = [ ...
        'consolidation_seconds includes sensitivity/horizon, phase diagnostics, final CSV writes ' ...
        'and CSV integrity verification; phase_seconds is included, not additive. ' ...
        'Selftest does not run phase diagnostics and reports phase_seconds = 0. ' ...
        'Pair execution, earlier provenance capture, final protocol_status JSON and any outer ZIP ' ...
        'are excluded. finished_at is captured after final CSV verification, before final status write.'];
    report.finished_at = aoi_utc_now();
    write_json(fullfile(outdir,'protocol_status.json'),report);
catch err
    report.status = 'failed'; report.full_grid_executed = false;
    report.scientific_pilot_executed = false;
    if isfield(report,'finished_at'), report=rmfield(report,'finished_at'); end
    report.error_identifier = err.identifier; report.error_message = err.message;
    write_json(fullfile(outdir,'protocol_status.json'),report);
    rethrow(err);
end
end

function tasks = selftest_tasks(plan)
% Use the three horizon triples, without extending the scientific horizon.
tasks = repmat(plan.base_pairs(1),3,1);
for k = 1:3
    trip = plan.horizon_triples_tick(k,:);
    idx = find(arrayfun(@(x) x.cfg.TA_tick==trip(1) && ...
        x.cfg.TB_tick==trip(2) && x.cfg.p_tick==trip(3) && ...
        x.cfg.phiB_tick==idivide(trip(2),int64(2)),plan.base_pairs),1);
    tasks(k) = plan.base_pairs(idx);
    tasks(k).pair_id = sprintf('integration_%02d',k);
    tasks(k).family = 'integration_only';
    tasks(k).cfg.t0_tick = int64(20000);
    tasks(k).cfg.t1_tick = int64(40000);
end
% Deliberately narrow range tests enlargement/reintegration, not new dynamics.
tasks(2).cfg.L_tick = int64([0 250]);
end

function tasks = integration_tasks(plan)
% Registros reais curtos para as mesmas rotinas usadas pelo piloto/campanha.
b = plan.base_pairs(strcmp({plan.base_pairs.base_id},plan.designated_phase_base_id));
tasks = repmat(b,6,1);
families = {'baseline','pminus','pplus','phaseminus','phaseplus','horizon'};
directions = [0 -1 1 -1 1 0];
for k = 1:6
    tasks(k).family = families{k}; tasks(k).direction = directions(k);
    tasks(k).pair_id = ['short_' b.base_id '_' families{k}];
    tasks(k).cfg.t0_tick = int64(20000); tasks(k).cfg.t1_tick = int64(40000);
end
tasks(2).cfg.p_tick = b.cfg.p_tick-int64(10);
tasks(3).cfg.p_tick = b.cfg.p_tick+int64(10);
tasks(4).cfg.phiB_tick = mod(b.cfg.phiB_tick-int64(1),b.cfg.TB_tick);
tasks(5).cfg.phiB_tick = mod(b.cfg.phiB_tick+int64(1),b.cfg.TB_tick);
tasks(6).cfg.t1_tick = int64(60000);
end

function [rec,summary,exceed] = execute_pair(task,outdir,expected_meta)
pair_clock = tic;
pairdir = fullfile(outdir,'pairs',task.pair_id);
aoi_prepare_output_dir(pairdir,['pair_' task.pair_id]);
pair_stage = 'initializing';
try
write_json(fullfile(pairdir,'pair_input.json'),task);
policies = {'FIFO','SUB'}; rr = cell(1,2);
simulation_seconds = zeros(1,2); export_seconds = zeros(1,2);
for ip = 1:2
    cfg = task.cfg; cfg.policy = policies{ip};
    before = aoi_provenance();
    require_same_sources(before,expected_meta);
    before.pair_id = task.pair_id;
    before.run_id = [task.pair_id '_' policies{ip}];
    before.family = task.family;
    pair_stage = ['simulation_' policies{ip}];
    timer = tic; rr{ip} = aoi_simulate(cfg); simulation_seconds(ip) = toc(timer);
    rr{ip}.execution = before;
    rr{ip}.pair_id = task.pair_id;
    rr{ip}.run_id = before.run_id;
end
pair_stage = 'range_and_comparison';
shared_clock = tic;
[rr,range] = expand_pair_range(rr);
comparison = aoi_compare_policies(rr{1},rr{2});
if ~comparison.all_metrics_evaluable
    error('aoi:ProtocolUndefinedMetric','Janela do protocolo contem metrica indefinida.');
end
shared_seconds = toc(shared_clock);
rec = struct('pair_id',task.pair_id,'base_id',task.base_id,'family',task.family, ...
    'direction',task.direction,'cfg',rr{1}.cfg,'PB_any',false, ...
    'L_expanded',range.expanded,'L_initial_max_tick',range.initial_max_tick, ...
    'L_final_max_tick',range.final_max_tick,'FIFO',struct(),'SUB',struct(), ...
    'comparison',comparison,'resources',struct());
summary = cell(6,30); exceed = cell(0,9);
obs = {'A','P','C'};
for ip = 1:2
    r = rr{ip}; r.range_adjustment = range;
    run_relative = ['pairs/' task.pair_id '/runs/' r.execution.run_id];
    rec.(policies{ip}) = struct('metrics',r.metrics, ...
        'coincidences',r.coincidences,'counters',r.counters,'execution',r.execution, ...
        'run_directory',run_relative,'deliveries_file', ...
        [run_relative '/' r.execution.run_id '_deliveries.csv'],'cost',struct());
    rec.PB_any = rec.PB_any || r.coincidences.PB>0;
    pair_stage = ['export_' policies{ip}];
    rundir = fullfile(pairdir,'runs',r.execution.run_id);
    timer = tic;
    exported=aoi_export_run(r,rundir,r.execution.run_id);
    verify_exported_csv(exported,r);
    % Preserve pair/range metadata independently of exporter schema.
    write_json(fullfile(rundir,[r.execution.run_id '_protocol_metadata.json']), ...
        struct('execution',r.execution,'range_adjustment',range,'pair_id',task.pair_id, ...
        'checks',comparison,'configuration',r.cfg));
    export_seconds(ip) = toc(timer);
    runfiles = file_inventory(rundir);
    rec.(policies{ip}).cost = struct('simulation_seconds',simulation_seconds(ip), ...
        'export_seconds',export_seconds(ip), ...
        'run_accounted_seconds',simulation_seconds(ip)+export_seconds(ip), ...
        'uncompressed_bytes',sum([runfiles.bytes]),'file_count',numel(runfiles), ...
        'coincidence_transition_rows',numel(r.coincidence_trace), ...
        'definition',['run_accounted_seconds = simulate + export; excludes shared pair ' ...
        'comparison/range, provenance, hashing, compression and orchestration.']);
    for io = 1:3
        m = r.metrics.(obs{io});
        row = (ip-1)*3+io;
        summary(row,:) = {task.pair_id,task.base_id,task.family,policies{ip},obs{io}, ...
            r.cfg.TA_tick,r.cfg.TB_tick,r.cfg.p_tick,r.cfg.phiB_tick, ...
            r.cfg.t0_tick,r.cfg.t1_tick,m.mean_I,m.peak_mean_I,m.supremum_I, ...
            m.renewals,m.valid_window,range.exceeded_initial,range.expanded, ...
            range.initial_max_tick,range.final_max_tick,r.coincidences.PB, ...
            r.coincidences.PB_window,r.cfg.code_version,r.cfg.spec_version, ...
            r.execution.runtime,r.execution.source_sha256,r.execution.fixture_sha256, ...
            r.counters.P.window_arrivals, ...
            double(r.counters.P.window_arrivals)/double(r.cfg.t1_tick-r.cfg.t0_tick)*double(r.cfg.I_tick), ...
            double(r.counters.P.window_arrivals)*double(r.cfg.p_tick)/double(r.cfg.t1_tick-r.cfg.t0_tick)};
        for j = 1:numel(r.cfg.L_tick)
            exceed(end+1,:) = {task.pair_id,task.base_id,task.family,policies{ip}, ...
                obs{io},r.cfg.L_tick(j),double(r.cfg.L_tick(j))/double(r.cfg.I_tick), ...
                m.E(j),m.exceed_ticks(j)}; %#ok<AGROW>
        end
    end
end
pair_stage = 'completion_marker';
require_same_sources(aoi_provenance(),expected_meta);
write_json(fullfile(pairdir,'pair_checks.json'),struct('comparison',comparison, ...
    'range_adjustment',range,'sources_unchanged',true));
files = file_inventory(pairdir);
marker = struct('status','complete','pair_id',task.pair_id, ...
    'scope','Simulation, common range, comparisons and exports complete; archive measured externally.', ...
    'source_sha256',expected_meta.source_sha256,'fixture_sha256',expected_meta.fixture_sha256, ...
    'files',files,'files_scope','Every pair payload file except this marker.');
write_json(fullfile(pairdir,'pair_complete.json'),marker);
pair_stage = 'compression';
archive_dir = fullfile(outdir,'archives');
if ~exist(archive_dir,'dir'), mkdir(archive_dir); end
archive_path = fullfile(archive_dir,[task.pair_id '.zip']);
archive_clock = tic;
zip(archive_path,[{files.path} {'pair_complete.json'}],pairdir);
archive_seconds = toc(archive_clock);
archive = dir(archive_path);
if isempty(archive) || archive.bytes==0, error('aoi:MissingPairArchive','Arquivo ZIP nao criado.'); end
allfiles = file_inventory(pairdir);
% A compressao nao pode modificar os payloads que o marcador identifica.
for k=1:numel(files)
    selected=find(strcmp({allfiles.path},files(k).path),1);
    if isempty(selected) || ~strcmp(allfiles(selected).sha256,files(k).sha256) || ...
            allfiles(selected).bytes~=files(k).bytes
        error('aoi:PairPayloadChanged','Payload do par mudou apos marcador: %s.',files(k).path);
    end
end
rec.resources = struct('pair_wall_seconds',toc(pair_clock), ...
    'shared_range_comparison_seconds',shared_seconds,'archive_seconds',archive_seconds, ...
    'pair_file_count',numel(allfiles),'pair_uncompressed_bytes',sum([allfiles.bytes]), ...
    'archive_relative_path',['archives/' task.pair_id '.zip'], ...
    'archive_bytes',archive.bytes,'archive_sha256',sha_file(archive_path), ...
    'complete_marker',['pairs/' task.pair_id '/pair_complete.json'], ...
    'definition',['pair_wall_seconds runs from pair reservation through compression and payload ' ...
    'inventory; excludes final archive hash and protocol-level consolidation. Byte counts include marker.']);
catch err
    complete_path=fullfile(pairdir,'pair_complete.json');
    if exist(complete_path,'file'), delete(complete_path); end
    write_json(fullfile(pairdir,'pair_failed.json'),struct('status','failed', ...
        'pair_id',task.pair_id,'stage',pair_stage,'error_identifier',err.identifier, ...
        'error_message',err.message,'partial_files_preserved',true, ...
        'retry_rule','Start a new output directory; never overwrite this partial pair.'));
    rethrow(err);
end
end

function verify_exported_csv(exported,r)
% Conferencia de termino e quantidade de linhas dos logs essenciais.
for k=1:numel(exported.files)
    path=exported.files{k};
    bytes=aoi_read_binary_file(path,'aoi:ExportReadback');
    if isempty(bytes) || bytes(end)~=10
        error('aoi:ExportReadback','CSV sem terminador final: %s.',path);
    end
    [~,name]=fileparts(path); expected=NaN;
    if ~isempty(strfind(name,'_coincidence_transitions')) %#ok<STREMP>
        expected=numel(r.coincidence_trace)+1;
    elseif ~isempty(strfind(name,'_deliveries')) %#ok<STREMP>
        expected=size(r.deliveries.A,1)+size(r.deliveries.P,1)+size(r.deliveries.C,1)+1;
    end
    if isfinite(expected) && sum(bytes==10)~=expected
        error('aoi:ExportReadback','Quantidade de linhas incorreta em %s.',path);
    end
end
end

function verify_pilot_inputs(validation,folder)
if ~strcmp(sha_file(fullfile(folder,'configuracoes_piloto.csv')),validation.csv_sha256) || ...
        ~strcmp(sha_file(fullfile(folder,'plano_piloto.json')),validation.json_sha256)
    error('aoi:PilotInputsChanged','Os arquivos declarativos do piloto mudaram; use uma nova execucao.');
end
end

function [rr,range] = expand_pair_range(rr)
initial = max(rr{1}.cfg.L_tick);
sup = int64(0); exceeded = false; obs = {'A','P','C'};
for ip = 1:2
    for io = 1:3
        m = rr{ip}.metrics.(obs{io});
        if isfield(m,'supremum_tick') && isfinite(m.supremum_tick)
            sup = max(sup,int64(m.supremum_tick));
        elseif isfinite(m.supremum_I)
            sup = max(sup,int64(round(m.supremum_I*double(rr{ip}.cfg.I_tick))));
        end
        exceeded = exceeded || (m.valid_window && sup>initial);
    end
end
step = idivide(rr{1}.cfg.I_tick,int64(4));
if step<=0 || mod(rr{1}.cfg.I_tick,int64(4))~=0
    error('aoi:ThresholdStep','A grade de L exige passo exato de 0.25 I.');
end
last = initial;
if exceeded
    last = idivide(sup+step-int64(1),step,'floor')*step;
    newL = unique([rr{1}.cfg.L_tick(:);(int64(0):step:last)']);
    for ip = 1:2
        rr{ip}.cfg.L_tick = newL(:)';
        for io = 1:3
            rr{ip}.metrics.(obs{io}) = aoi_metrics(rr{ip}.deliveries.(obs{io}),rr{ip}.cfg);
        end
        rr{ip}.L_range_exceeded = false;
        for io = 1:3
            rr{ip}.L_range_exceeded = rr{ip}.L_range_exceeded || ...
                rr{ip}.metrics.(obs{io}).L_range_exceeded;
        end
        if rr{ip}.L_range_exceeded
            error('aoi:RangeStillExceeded','L ampliado nao cobre o supremo observado.');
        end
    end
end
range = struct('exceeded_initial',exceeded,'expanded',exceeded, ...
    'initial_max_tick',initial,'final_max_tick',last, ...
    'observed_pair_supremum_tick',sup,'step_tick',step, ...
    'method','Same L for both policies; reintegrate saved deliveries; do not resimulate.');
end

function [rows,hrows] = sensitivity_rows(records,plan)
rows = cell(0,18); hrows = cell(0,13);
base = records(strcmp({records.family},'baseline'));
for k = 1:numel(base)
    b = base(k);
    minus = find_record(records,b.base_id,'pminus');
    plus = find_record(records,b.base_id,'pplus');
    if ~isempty(minus) || ~isempty(plus)
        rows = [rows;aoi_protocol_sensitivity(b,minus,plus,'p',plan.threshold_mean_p_I,0.01)]; %#ok<AGROW>
    end
    minus = find_record(records,b.base_id,'phaseminus');
    plus = find_record(records,b.base_id,'phaseplus');
    if ~isempty(minus) || ~isempty(plus)
        rows = [rows;aoi_protocol_sensitivity(b,minus,plus,'phaseB',plan.threshold_mean_phase_I,0.001)]; %#ok<AGROW>
    end
    h = find_record(records,b.base_id,'horizon');
    if ~isempty(h), hrows = [hrows;one_horizon(b,h,plan.threshold_horizon_I_or_fraction)]; end %#ok<AGROW>
end
end

function r = find_record(records,baseid,family)
k = find(strcmp({records.base_id},baseid) & strcmp({records.family},family));
if numel(k)>1, error('aoi:DuplicatePair','Mais de um par para configuracao/familia.'); end
r = records(k);
end

function rows = one_horizon(b,h,threshold)
rows = cell(0,13); obs = {'A','P','C'}; entities = {'FIFO','SUB','GAIN'};
metric = {'mean_I','peak_mean_I','supremum_I','E'};
allL = union(b.cfg.L_tick(:),h.cfg.L_tick(:));
for io = 1:3
    for ie = 1:3
        for im = 1:4
            limits = NaN; if strcmp(metric{im},'E'), limits = double(allL); end
            for j = 1:numel(limits)
                L = limits(j); v0 = metric_value(b,entities{ie},obs{io},metric{im},L);
                v1 = metric_value(h,entities{ie},obs{io},metric{im},L);
                tol = NaN; flag = NaN;
                if ~strcmp(metric{im},'supremum_I')
                    tol = threshold; flag = abs(v1-v0)>tol;
                end
                rows(end+1,:) = {b.base_id,entities{ie},obs{io},metric{im},L,v0,v1,v1-v0, ...
                    tol,flag,b.cfg.t0_tick,b.cfg.t1_tick,h.cfg.t1_tick}; %#ok<AGROW>
            end
        end
    end
end
end

function value = metric_value(r,entity,obs,name,L)
if isempty(r), value = NaN; return; end
if strcmp(entity,'GAIN')
    value = metric_value(r,'FIFO',obs,name,L)-metric_value(r,'SUB',obs,name,L);
    return;
end
m = r.(entity).metrics.(obs);
if ~strcmp(name,'E'), value = m.(name); return; end
idx = find(r.cfg.L_tick==int64(L),1);
if ~isempty(idx)
    value = m.E(idx);
else
    if isfield(m,'supremum_tick') && isfinite(m.supremum_tick)
        upper = int64(m.supremum_tick);
    else
        error('aoi:MissingExactSupremum','A consolidacao exige supremum_tick para limites ausentes.');
    end
    if int64(L) >= upper
        value = 0; % Exact: age never exceeds a threshold at/above its supremum.
    else
        error('aoi:IncompatibleThresholds','Limite ausente dentro da faixa relevante.');
    end
end
end

function info = phase_diagnostics(records,outdir)
% Sensibilidade descritiva: diferencas em idade/TB; E ja adimensional.
rows = cell(0,27); delivery_rows = cell(0,15); hist_rows = cell(0,8);
base = records(strcmp({records.family},'baseline'));
for k = 1:numel(base)
    b = base(k); minus = find_record(records,b.base_id,'phaseminus');
    plus = find_record(records,b.base_id,'phaseplus');
    if isempty(minus) && isempty(plus), continue; end
    raw = aoi_protocol_sensitivity(b,minus,plus,'phaseB',0.01,0.001);
    tbI = double(b.cfg.TB_tick)/double(b.cfg.I_tick);
    for j = 1:size(raw,1)
        divisor = tbI; unit = 'difference_in_age_divided_by_TB';
        if strcmp(raw{j,5},'E'), divisor=1; unit='difference_in_fraction'; end
        dm=raw{j,10}; dp=raw{j,11}; dc=raw{j,12};
        rows(end+1,:) = [raw(j,:) {unit,tbI,dm/divisor,dp/divisor,dc/divisor, ...
            abs(dm/divisor),abs(dp/divisor),abs(dm),abs(dp)}]; %#ok<AGROW>
    end
    neighbours = {minus,plus};
    for q = 1:2
        n = neighbours{q}; if isempty(n), continue; end
        for policy = {'FIFO','SUB'}
            pol=policy{1};
            d0 = read_deliveries(fullfile(outdir,strrep(b.(pol).deliveries_file,'/',filesep)));
            d1 = read_deliveries(fullfile(outdir,strrep(n.(pol).deliveries_file,'/',filesep)));
            for observation = {'A','P','C'}
                obs=observation{1};
                part = delivery_shifts(b,n,pol,obs,d0.(obs),d1.(obs));
                delivery_rows = [delivery_rows;part]; %#ok<AGROW>
                if isempty(part), continue; end
                labels = unique(part(:,11));
                for lab = 1:numel(labels)
                    chosen = strcmp(part(:,11),labels{lab});
                    values = cell2mat(part(chosen,10));
                    finite_values = unique(values(isfinite(values)));
                    for x = 1:numel(finite_values)
                        shift = finite_values(x);
                        hist_rows(end+1,:) = {b.base_id,pol,obs,n.family,labels{lab}, ...
                            shift,sum(values==shift),'delivery_tick_difference'}; %#ok<AGROW>
                    end
                    if any(~isfinite(values))
                        hist_rows(end+1,:) = {b.base_id,pol,obs,n.family,labels{lab}, ...
                            NaN,sum(~isfinite(values)),'unmatched_generation'}; %#ok<AGROW>
                    end
                end
            end
        end
    end
end
header = [sensitivity_header() {'normalization','TB_I','normalized_dminus', ...
    'normalized_dplus','normalized_central_deviation','abs_normalized_dminus', ...
    'abs_normalized_dplus','abs_dminus','abs_dplus'}];
write_csv(fullfile(outdir,'phase_normalized.csv'),header,rows);
write_csv(fullfile(outdir,'phase_delivery_shifts.csv'), ...
    {'base_id','policy','observation','perturbation','generated_tick','base_delivery_tick', ...
    'perturbed_delivery_tick','base_in_window','perturbed_in_window','shift_tick', ...
    'classification','phase_delta_tick','additional_B_periods','t0_tick','t1_tick'},delivery_rows);
write_csv(fullfile(outdir,'phase_delivery_histogram.csv'), ...
    {'base_id','policy','observation','perturbation','classification','shift_tick','count','quantity'},hist_rows);
info=struct('normalized_metric_rows',size(rows,1),'delivery_rows',size(delivery_rows,1), ...
    'histogram_rows',size(hist_rows,1), ...
    'delivery_window','Renewal convention t0 < delivery_tick <= t1; initial state not counted as renewal.', ...
    'matching','Match the same generated_tick, never row number; retain entries in either window.', ...
    'boundary_interpretation',['Common generation crossing a window edge is a boundary effect. ' ...
    'Only one exported occurrence is not automatically loss: finite horizon may censor a later delivery.'], ...
    'opportunity_interpretation',['At C, extra B periods = (delivery shift - actual phase delta)/TB. ' ...
    'An integer nonzero value identifies additional/earlier opportunities descriptively, not an isolated causal effect.']);
end

function rows=delivery_shifts(b,n,policy,obs,d0,d1)
generations=union(d0(:,2),d1(:,2));
rows=cell(numel(generations),15); count=0;
t0=b.cfg.t0_tick; t1=b.cfg.t1_tick;
% A perturbacao pode cruzar zero: a direcao e o delta fisico de um tick.
delta=int64(n.direction); TB=b.cfg.TB_tick;
[in0,index0]=ismember(generations,d0(:,2)); [in1,index1]=ismember(generations,d1(:,2));
for k=1:numel(generations)
    v0=NaN; v1=NaN; win0=false; win1=false; shift=NaN; extra=NaN;
    if in0(k), v0=double(d0(index0(k),1)); win0=v0>double(t0) && v0<=double(t1); end
    if in1(k), v1=double(d1(index1(k),1)); win1=v1>double(t0) && v1<=double(t1); end
    if ~win0 && ~win1, continue; end
    if in0(k) && in1(k)
        shift=v1-v0;
        if strcmp(obs,'C') && mod(int64(shift)-delta,TB)==0
            extra=double(idivide(int64(shift)-delta,TB));
        end
        if win0~=win1
            label='window_boundary_crossing';
        elseif shift==0
            label='unchanged';
        elseif abs(shift)==1
            label='one_tick_shift';
        elseif isfinite(extra) && extra~=0
            label='additional_B_opportunity_shift';
        else
            label='other_delivery_shift';
        end
    elseif in0(k)
        label='base_only_in_export_unresolved';
    else
        label='perturbed_only_in_export_unresolved';
    end
    count=count+1;
    rows(count,:)={b.base_id,policy,obs,n.family,generations(k),v0,v1,win0,win1,shift, ...
        label,delta,extra,t0,t1};
end
rows=rows(1:count,:);
end

function deliveries=read_deliveries(path)
f=fopen(path,'r'); if f<0,error('aoi:DeliveryRead','Nao foi possivel ler %s.',path);end
cleanup=onCleanup(@() fclose(f)); %#ok<NASGU>
v=textscan(f,'%s%f%f%f%f%f%f%f%f','Delimiter',',','HeaderLines',1);
deliveries=struct();
for observation={'A','P','C'}
    obs=observation{1}; use=strcmp(v{1},obs);
    deliveries.(obs)=int64([v{2}(use),v{3}(use)]);
end
end

function write_costs(outdir,records)
rows=cell(0,10); pairrows=cell(0,8);
for k=1:numel(records)
    r=records(k);
    for pol={'FIFO','SUB'}
        p=pol{1}; c=r.(p).cost;
        rows(end+1,:)={r.pair_id,p,c.simulation_seconds,c.export_seconds, ...
            c.run_accounted_seconds,c.file_count,c.uncompressed_bytes, ...
            c.coincidence_transition_rows,k==1 && strcmp(p,'FIFO'),r.(p).execution.runtime}; %#ok<AGROW>
    end
    c=r.resources;
    pairrows(end+1,:)={r.pair_id,c.pair_wall_seconds,c.shared_range_comparison_seconds, ...
        c.archive_seconds,c.pair_file_count,c.pair_uncompressed_bytes,c.archive_bytes,c.archive_sha256}; %#ok<AGROW>
end
write_csv(fullfile(outdir,'run_costs.csv'),{'pair_id','policy','simulation_seconds', ...
    'export_seconds','run_accounted_seconds','file_count','uncompressed_bytes', ...
    'coincidence_transition_rows','first_run_may_include_JIT','runtime'},rows);
write_csv(fullfile(outdir,'pair_costs.csv'),{'pair_id','pair_wall_seconds', ...
    'shared_range_comparison_seconds','archive_seconds','file_count','uncompressed_bytes', ...
    'archive_bytes','archive_sha256'},pairrows);
end

function files=file_inventory(root,prefix)
if nargin<2,prefix='';end
files=struct('path',{},'bytes',{},'sha256',{}); listing=dir(fullfile(root,strrep(prefix,'/',filesep)));
for k=1:numel(listing)
    entry=listing(k); if strcmp(entry.name,'.') || strcmp(entry.name,'..'),continue;end
    rel=[prefix entry.name];
    if entry.isdir
        children=file_inventory(root,[rel '/']);
        files=[files children]; %#ok<AGROW>
    else
        item=struct('path',rel,'bytes',entry.bytes, ...
            'sha256',sha_file(fullfile(root,strrep(rel,'/',filesep))));
        files(end+1)=item; %#ok<AGROW>
    end
end
if ~isempty(files),[~,order]=sort({files.path});files=files(order);end
end

function h=sha_file(path)
h=aoi_sha256_bytes(aoi_read_binary_file(path,'aoi:HashRead'));
end

function h = summary_header()
h = {'pair_id','base_id','family','policy','observation','TA_tick','TB_tick','p_tick', ...
    'phiB_tick','t0_tick','t1_tick','mean_I','peak_mean_I','supremum_I','renewals', ...
    'valid_window','L_range_exceeded_initial','L_expanded','L_initial_max_tick', ...
    'L_final_max_tick','PB_total','PB_window','code_version','spec_version', ...
    'runtime','source_sha256','fixture_sha256','P_offered_arrivals_window', ...
    'P_offered_arrivals_per_I','P_offered_workload_ratio'};
end
function h = sensitivity_header()
h = {'base_id','factor','entity','observation','metric','L_tick','Mminus','M0','Mplus', ...
    'dminus','dplus','central_deviation','perturbation_I', ...
    'threshold','sensitive','class','minus_executed','plus_executed'};
end
function h = horizon_header()
h = {'base_id','entity','observation','metric','L_tick','M_original','M_extended', ...
    'difference','threshold','investigate','t0_tick','original_t1_tick','extended_t1_tick'};
end

function write_json(path,value)
encoded=jsonencode(json_safe(value));
verified_binary_write(path,unicode2native([encoded char(10)],'UTF-8'));
end

function write_csv(path,header,rows)
if size(rows,2)~=numel(header)
    error('aoi:ProtocolCSV','Numero de colunas difere do cabecalho.');
end
lines=cell(size(rows,1)+1,1); lines{1}=strjoin(header,',');
for i = 1:size(rows,1)
    vals = cell(1,size(rows,2));
    for j = 1:size(rows,2)
        v = rows{i,j};
        if ischar(v)
            vals{j} = ['"' strrep(v,'"','""') '"'];
        elseif islogical(v)
            vals{j} = sprintf('%d',v);
        elseif isa(v,'int64')
            vals{j} = sprintf('%d',v);
        elseif isnumeric(v) && isscalar(v)
            vals{j} = sprintf('%.17g',v);
        else
            error('aoi:ProtocolCSV','Celula nao escalar na exportacao.');
        end
    end
    lines{i+1}=strjoin(vals,',');
end
bytes=unicode2native([strjoin(lines,char(10)) char(10)],'UTF-8');
verified_binary_write(path,bytes);
[~,name,extension]=fileparts(path);
proof=struct('file',[name extension],'expected_bytes',numel(bytes), ...
    'expected_sha256',aoi_sha256_bytes(uint8(bytes)), ...
    'expected_records',size(rows,1),'expected_columns',numel(header), ...
    'expected_newline_count',sum(bytes==10),'expected_header',{header}, ...
    'verification','Expected content is built in memory before write; full binary readback before and after rename.');
write_json([path '.integrity.json'],proof);
end

function verified_binary_write(path,bytes)
% Uma unica escrita binaria de UTF-8 pre-montado, em arquivo temporario.
% Compara os bytes completos apos fechar e apos renomear. O temporario fica
% preservado em falhas, permitindo investigar disco cheio ou escrita parcial.
bytes=uint8(bytes(:)); folder=fileparts(path);
temporary=[tempname(folder) '.pending'];
f=fopen(temporary,'wb');
if f<0,error('aoi:ProtocolWrite','Nao foi possivel criar %s.',temporary);end
try
    written=fwrite(f,bytes,'uint8'); [message,errnum]=ferror(f);
catch err
    fclose(f); rethrow(err);
end
closed=fclose(f);
if written~=numel(bytes) || errnum~=0 || closed~=0
    error('aoi:ProtocolWrite','Escrita/fechamento incompleto de %s: %s.',temporary,message);
end
if ~isequal(read_binary(temporary),bytes)
    error('aoi:ProtocolReadback','Conteudo temporario difere dos bytes esperados: %s.',temporary);
end
[ok,message]=movefile(temporary,path,'f');
if ~ok,error('aoi:ProtocolWrite','Falha ao concluir %s: %s.',path,message);end
if ~isequal(read_binary(path),bytes)
    error('aoi:ProtocolReadback','Conteudo final difere dos bytes esperados: %s.',path);
end
end

function bytes=read_binary(path)
bytes=aoi_read_binary_file(path,'aoi:ProtocolReadback');
end

function result=verify_csv_proofs(outdir)
listing=dir(fullfile(outdir,'*.csv.integrity.json'));
proofs=cell(numel(listing),1);
for k=1:numel(listing)
    proof=jsondecode(fileread(fullfile(outdir,listing(k).name)));
    bytes=read_binary(fullfile(outdir,proof.file));
    if numel(bytes)~=proof.expected_bytes || ...
            ~strcmp(aoi_sha256_bytes(bytes),proof.expected_sha256) || ...
            sum(bytes==10)~=proof.expected_newline_count || isempty(bytes) || bytes(end)~=10
        error('aoi:ConsolidatedIntegrity','Arquivo consolidado incompleto ou alterado: %s.',proof.file);
    end
    proofs{k}=proof;
end
result=struct('status','passed','checked_files',numel(proofs),'files',{proofs}, ...
    'scope','All protocol-level CSVs, checked against bytes/hash/newlines derived before writing.');
end

function y = json_safe(x)
% Octave jsonencode has restrictions on int64 scalars. JSON numbers here
% remain exact up to 2^53; larger accumulators are decimal strings.
if isstruct(x)
    y = x; names = fieldnames(x);
    for k = 1:numel(x)
        for j = 1:numel(names), y(k).(names{j}) = json_safe(x(k).(names{j})); end
    end
elseif iscell(x)
    y = cell(size(x));
    for k = 1:numel(x), y{k} = json_safe(x{k}); end
elseif isinteger(x)
    if isa(x,'uint64')
        exactly_representable = all(x(:) <= uint64(flintmax));
    elseif isa(x,'int64')
        limit = int64(flintmax);
        exactly_representable = all(x(:) >= -limit & x(:) <= limit);
    else
        exactly_representable = true;
    end
    if exactly_representable
        y = double(x);
    else
        y = arrayfun(@(v) sprintf('%d',v),x,'UniformOutput',false);
        if isscalar(x), y = y{1}; end
    end
else
    y = x;
end
end

function require_same_sources(actual,expected)
if ~strcmp(actual.source_sha256,expected.source_sha256) || ...
        ~strcmp(actual.fixture_sha256,expected.fixture_sha256)
    error('aoi:ProtocolSourcesChanged', ...
        'Fontes ou referencias mudaram durante a campanha; resultados parciais preservados.');
end
end
