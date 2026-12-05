function report = aoi_export_run(r, outdir, run_id)
%AOI_EXPORT_RUN Exporta uma execução auditável em CSV UTF-8 sem toolboxes.
% Ticks inteiros são escritos diretamente como números decimais inteiros.
% Os CSVs usam ponto decimal e vírgula separadora. Arquivos com o mesmo
% run_id nao sao sobrescritos: use outro diretorio ou identificador.
% Os registros de eventos e coincidencias sao
% exportados quando esses campos existem, mesmo vazios (só cabeçalho).
if nargin < 3 || ~ischar(run_id) || isempty(regexp(run_id, ...
        '^[A-Za-z0-9][A-Za-z0-9_-]*$', 'once'))
    error('aoi:InvalidRunId', 'run_id deve conter apenas letras ASCII, dígitos, _ ou -.');
end
if ~ischar(outdir) || isempty(outdir)
    error('aoi:InvalidOutputDirectory', 'outdir deve ser um vetor de caracteres não vazio.');
end
if ~exist(outdir, 'dir')
    [ok, msg] = mkdir(outdir);
    if ~ok
        error('aoi:CreateDirectory', '%s', msg);
    end
end
if ~isempty(dir(fullfile(outdir,[run_id '_*.csv'])))
    error('aoi:ExportExists', 'Ja existem CSVs deste run_id; use uma pasta nova.');
end
if isfield(r,'run_id') && ~strcmp(r.run_id,run_id)
    error('aoi:ExportRunIdMismatch', 'run_id do resultado difere do identificador de exportacao.');
end
report = struct('run_id', run_id, 'files', {{}}, 'file_count', 0);
observations = {'A','P','C'};
state_names = {'A_s','A_w','P_s','P_w','B_s','B_w','uC_tick'};

% Metadados: os runners capturam a procedencia ANTES de executar o motor.
% Se faltarem, a captura na exportacao nao atesta o instante da simulacao.
if isfield(r,'execution') && ~isempty(r.execution)
    execution = r.execution;
    provenance_stage = 'execution_start';
elseif exist('aoi_provenance','file') == 2
    execution = aoi_provenance();
    provenance_stage = 'export';
else
    execution = struct();
    provenance_stage = 'unavailable';
end
metadata_names = {'runtime','executed_at','source_sha256','fixture_sha256', ...
    'fixture_version'};
rows = {'run_id',run_id; 'pair_id',optional_field(r,'pair_id'); ...
    'provenance_stage',provenance_stage; ...
    'code_version',optional_field(r.cfg,'code_version'); ...
    'spec_version',optional_field(r.cfg,'spec_version'); ...
    'L_range_exceeded',optional_field(r,'L_range_exceeded')};
for k = 1:numel(metadata_names)
    rows(end+1,:) = {metadata_names{k},optional_field(execution,metadata_names{k})};
end
f = fullfile(outdir,[run_id '_metadata.csv']);
write_csv(f,{'quantity','value'},rows);
report.files{end+1} = f;
rows = cell(0,2);
if isfield(execution,'files')
    rows = cell(numel(execution.files),2);
    for k = 1:numel(execution.files)
        rows(k,:) = {execution.files(k).path,execution.files(k).sha256};
    end
end
f = fullfile(outdir,[run_id '_source_files.csv']);
write_csv(f,{'path','sha256'},rows);
report.files{end+1} = f;

% Configuração: valores legíveis, incluindo o vetor L_tick.
f = fullfile(outdir, [run_id '_config.csv']);
names = fieldnames(r.cfg);
rows = cell(numel(names),2);
for k = 1:numel(names)
    rows(k,:) = {names{k}, r.cfg.(names{k})};
end
% Repetir a procedencia no arquivo de configuracao permite auditar um CSV
% isolado. Os campos de versao acima permanecem unicos.
config_metadata = {'run_id',run_id; 'pair_id',optional_field(r,'pair_id'); ...
    'runtime',optional_field(execution,'runtime'); ...
    'executed_at',optional_field(execution,'executed_at'); ...
    'source_sha256',optional_field(execution,'source_sha256'); ...
    'fixture_sha256',optional_field(execution,'fixture_sha256'); ...
    'provenance_stage',provenance_stage};
for k = 1:size(config_metadata,1)
    existing = find(strcmp(rows(:,1),config_metadata{k,1}));
    if isempty(existing)
        rows(end+1,:) = config_metadata(k,:);
    else
        rows(existing(1),:) = config_metadata(k,:);
    end
end
write_csv(f, {'parameter','value'}, rows);
report.files{end+1} = f;

% Três pontos observados, com estatísticas exatas para conferência.
summary_names = {'mean_I','peak_mean_I','supremum_I','age_final_I', ...
    'renewals','peak_count','peak_sum_tick','last_generated_tick', ...
    'area2_tick2','window_ticks','defined_ticks','valid_window', ...
    'supremum_tick','L_range_exceeded'};
rows = cell(3, 1+numel(summary_names));
for k = 1:3
    obs = observations{k};
    rows{k,1} = obs;
    for j = 1:numel(summary_names)
        rows{k,j+1} = optional_field(r.metrics.(obs), summary_names{j});
    end
end
f = fullfile(outdir, [run_id '_summary.csv']);
write_csv(f, [{'observation'}, summary_names], rows);
report.files{end+1} = f;

% Uma linha por limite, preservando a fração e seu numerador exato.
nL = numel(r.cfg.L_tick);
rows = cell(3*nL, 6);
for k = 1:3
    m = r.metrics.(observations{k});
    if numel(m.E) ~= nL || numel(m.exceed_ticks) ~= nL
        error('aoi:ExportThresholdSize', 'Os tamanhos dos limites e das excedências diferem.');
    end
    for j = 1:nL
        rows((k-1)*nL+j,:) = {observations{k},r.cfg.L_tick(j), ...
            double(r.cfg.L_tick(j))/double(r.cfg.I_tick),m.E(j), ...
            m.exceed_ticks(j),m.window_ticks};
    end
end
f = fullfile(outdir, [run_id '_exceedance.csv']);
write_csv(f, {'observation','L_tick','L_I','E','exceed_ticks','window_ticks'}, rows);
report.files{end+1} = f;

% seq começa em zero: generated_tick / I_tick, não o índice da linha.
total = 0;
for k = 1:3
    total = total + size(r.deliveries.(observations{k}),1);
end
rows = cell(total,9);
row = 0;
for k = 1:3
    d = r.deliveries.(observations{k});
    latest_generated = int64(-1);
    for j = 1:size(d,1)
        row = row+1;
        if mod(d(j,2),int64(r.cfg.I_tick)) ~= 0
            error('aoi:ExportSequence', 'Um tick de geração não é múltiplo do intervalo da origem.');
        end
        seq = idivide(int64(d(j,2)),int64(r.cfg.I_tick),'floor');
        age_before = NaN;
        if latest_generated >= 0
            age_before = d(j,1)-latest_generated;
        end
        renews = d(j,2) > latest_generated;
        latest_generated = max(latest_generated,d(j,2));
        age_after = d(j,1)-latest_generated;
        rows(row,:) = {observations{k},d(j,1),d(j,2),seq, ...
            double(d(j,1))/double(r.cfg.I_tick),double(d(j,2))/double(r.cfg.I_tick), ...
            age_before,age_after,renews};
    end
end
f = fullfile(outdir, [run_id '_deliveries.csv']);
write_csv(f, {'observation','delivery_tick','generated_tick','seq','delivery_I','generated_I', ...
    'age_before_tick','age_after_tick','renews'}, rows);
report.files{end+1} = f;

% Cada transição contém estados antes/depois e metadados do evento.
if isfield(r,'trace')
    header = {'t_tick','event','event_id','seq','generated_tick','action','discard_reason','discarded_seq'};
    for j = 1:7
        header{end+1} = ['before_' state_names{j}];
    end
    for j = 1:7
        header{end+1} = ['after_' state_names{j}];
    end
    rows = cell(numel(r.trace), numel(header));
    for k = 1:numel(r.trace)
        e = r.trace(k);
        rows(k,1:8) = {e.t_tick, optional_field(e,'event'), optional_field(e,'event_id'), ...
            optional_field(e,'seq'), optional_field(e,'generated_tick'), ...
            optional_field(e,'action'), optional_field(e,'discard_reason'), optional_field(e,'discarded_seq')};
        rows(k,9:15) = state_cells(e.before);
        rows(k,16:22) = state_cells(e.after);
    end
    f = fullfile(outdir, [run_id '_trace.csv']);
    write_csv(f, header, rows);
    report.files{end+1} = f;
    if isfield(r.trace,'counters_before') && isfield(r.trace,'counters_after') && ...
            isfield(r.trace,'window_counters_before') && isfield(r.trace,'window_counters_after')
        rows = cell(3*numel(r.trace),15);
        stages = {'A','P','B'};
        for k = 1:numel(r.trace)
            e = r.trace(k);
            for j = 1:3
                row = 3*(k-1)+j;
                rows(row,1:3) = {optional_field(e,'event_id'),e.t_tick,stages{j}};
                rows(row,4:6) = num2cell(e.counters_before(j,:));
                rows(row,7:9) = num2cell(e.counters_after(j,:));
                rows(row,10:12) = num2cell(e.window_counters_before(j,:));
                rows(row,13:15) = num2cell(e.window_counters_after(j,:));
            end
        end
        f = fullfile(outdir, [run_id '_trace_counters.csv']);
        write_csv(f, {'event_id','t_tick','stage','before_arrivals','before_completed', ...
            'before_dropped','after_arrivals','after_completed','after_dropped', ...
            'window_before_arrivals','window_before_completed','window_before_dropped', ...
            'window_after_arrivals','window_after_completed','window_after_dropped'},rows);
        report.files{end+1} = f;
    end
end

% Estados antes/depois do grupo e IDs para localizar suas transicoes.
if isfield(r,'coincidence_log')
    header = {'t_tick','PB','AP','GA','GA_full','first_event_id','last_event_id'};
    for j = 1:7
        header{end+1} = ['before_' state_names{j}];
    end
    for j = 1:7
        header{end+1} = ['after_group_' state_names{j}];
    end
    rows = cell(numel(r.coincidence_log), numel(header));
    for k = 1:numel(r.coincidence_log)
        e = r.coincidence_log(k);
        rows(k,1:7) = {e.t_tick,e.PB,e.AP,e.GA,e.GA_full, ...
            e.first_event_id,e.last_event_id};
        rows(k,8:14) = state_cells(e.before);
        rows(k,15:21) = state_cells(e.after_group);
    end
    f = fullfile(outdir, [run_id '_coincidence_log.csv']);
    write_csv(f, header, rows);
    report.files{end+1} = f;
end

% Todas as transicoes de horarios coincidentes, mesmo com trace desativado.
% event_id e t_tick ligam os estados intermediarios ao grupo acima.
if isfield(r,'coincidence_trace')
    header = {'t_tick','event','event_id','seq','generated_tick','action', ...
        'discard_reason','discarded_seq'};
    for j = 1:7
        header{end+1} = ['before_' state_names{j}];
    end
    for j = 1:7
        header{end+1} = ['after_' state_names{j}];
    end
    count_fields = {'counters_before','counters_after', ...
        'window_counters_before','window_counters_after'};
    counter_stages = {'A','P','B'};
    quantities = {'arrivals','completed','dropped'};
    for q = 1:4
        for st = 1:3
            for v = 1:3
                header{end+1} = [count_fields{q} '_' counter_stages{st} '_' quantities{v}];
            end
        end
    end
    rows = cell(numel(r.coincidence_trace),numel(header));
    for k = 1:numel(r.coincidence_trace)
        e = r.coincidence_trace(k);
        rows(k,1:8) = {e.t_tick,e.event,e.event_id,e.seq,e.generated_tick, ...
            e.action,e.discard_reason,e.discarded_seq};
        rows(k,9:15) = state_cells(e.before);
        rows(k,16:22) = state_cells(e.after);
        column = 23;
        for q = 1:4
            counters = e.(count_fields{q});
            for st = 1:3
                rows(k,column:column+2) = num2cell(counters(st,:));
                column = column+3;
            end
        end
    end
    f = fullfile(outdir,[run_id '_coincidence_transitions.csv']);
    write_csv(f,header,rows);
    report.files{end+1} = f;
end

counter_names = {'arrivals','completed','dropped','window_arrivals', ...
    'window_completed','window_dropped','unused_opportunities','window_unused_opportunities'};
stages = {'A','P','B'};
rows = cell(3,1+numel(counter_names));
for k = 1:3
    rows{k,1} = stages{k};
    for j = 1:numel(counter_names)
        rows{k,j+1} = optional_field(r.counters.(stages{k}),counter_names{j});
    end
end
f = fullfile(outdir, [run_id '_counters.csv']);
write_csv(f, [{'stage'},counter_names], rows);
report.files{end+1} = f;

% A carga oferecida inclui chegadas descartadas: não é a utilização de P.
window_ticks = int64(r.cfg.t1_tick)-int64(r.cfg.t0_tick);
arrivals_P = int64(r.counters.P.window_arrivals);
demand_ticks = arrivals_P.*int64(r.cfg.p_tick);
offered_load = double(demand_ticks)/double(window_ticks);
f = fullfile(outdir, [run_id '_offered_load.csv']);
write_csv(f, {'offered_load_P','window_arrivals_P','p_tick','demand_ticks','window_ticks'}, ...
    {offered_load,arrivals_P,r.cfg.p_tick,demand_ticks,window_ticks});
report.files{end+1} = f;

% Diagnósticos escalares/vetoriais usam o formato comum nome/valor.
small_structs = {'coincidences','gaps','diagnostics'};
for k = 1:numel(small_structs)
    name = small_structs{k};
    if isfield(r,name)
        names = fieldnames(r.(name));
        rows = cell(numel(names),2);
        for j = 1:numel(names)
            rows(j,:) = {names{j}, r.(name).(names{j})};
        end
        f = fullfile(outdir, [run_id '_' name '.csv']);
        write_csv(f, {'quantity','value'}, rows);
        report.files{end+1} = f;
    end
end
if isfield(r,'final_state')
    f = fullfile(outdir, [run_id '_final_state.csv']);
    write_csv(f, state_names, state_cells(r.final_state));
    report.files{end+1} = f;
end
report.file_count = numel(report.files);
end

function value = optional_field(s, name)
if isfield(s,name)
    value = s.(name);
else
    value = '';
end
end

function cells = state_cells(state)
if ~isnumeric(state) || numel(state) ~= 7
    error('aoi:ExportState', 'Cada estado deve conter sete valores numéricos.');
end
cells = num2cell(reshape(state,1,7));
end

function write_csv(path, header, rows)
[fid,msg] = fopen(path,'w','n','UTF-8');
if fid < 0
    error('aoi:ExportOpen', 'Não foi possível abrir %s: %s', path, msg);
end
cleanup = onCleanup(@() fclose(fid)); %#ok<NASGU>
write_row(fid, header);
for k = 1:size(rows,1)
    write_row(fid, rows(k,:));
end
[msg,errnum] = ferror(fid);
if errnum ~= 0
    error('aoi:ExportWrite', 'Não foi possível concluir %s: %s', path, msg);
end
end

function write_row(fid, values)
for j = 1:numel(values)
    if j > 1
        fprintf(fid,',');
    end
    value = value_text(values{j});
    if any(value == ',') || any(value == '"') || any(value == char(10)) || any(value == char(13))
        value = ['"' strrep(value,'"','""') '"'];
    end
    fprintf(fid,'%s',value);
end
fprintf(fid,'\n');
end

function value = value_text(value)
if ischar(value)
    return;
elseif isempty(value)
    value = '';
elseif isnumeric(value) || islogical(value)
    if ~isreal(value)
        error('aoi:ExportValue', 'Valores complexos não são aceitos no CSV.');
    end
    if numel(value) > 1
        items = cell(1,numel(value));
        for j = 1:numel(value)
            items{j} = value_text(value(j));
        end
        value = ['[' strjoin(items,' ') ']'];
    elseif isinteger(value)
        value = sprintf('%d',value);
    elseif islogical(value)
        value = sprintf('%d',value);
    else
        value = sprintf('%.17g',value);
    end
else
    error('aoi:ExportValue', 'Valores CSV devem ser caracteres, numéricos ou lógicos.');
end
end
