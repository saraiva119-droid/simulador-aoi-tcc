function report = run_week3_tests(outdir)
% RUN_WEEK3_TESTS Confere o simulador com referencias analiticas e tracos manuais.
% Uso: executar run_all_week3 na raiz; ou adicionar matlab ao path.
% As referencias sao fixadas no JSON antes da execucao do simulador.
% Toda divergencia e registrada e provoca erro ao final, inclusive em lote.
base = fileparts(mfilename('fullpath'));
if nargin < 1, outdir = ''; end
outdir = aoi_prepare_output_dir(outdir, 'suite');
provenance = aoi_provenance(); % Identificar fontes ANTES de executar testes.
J = jsondecode(fileread(fullfile(base, '..', 'data', 'Dados_Verificacao_Semana2.json')));
A = J.automation;
checks = 0; failures = {}; groups = {}; cache = struct();
tic;
runtime = provenance.runtime;
fprintf('Verificacao da semana 3 | %s\n', runtime);

for k = 1:numel(A.simulation_cases)
    c = item(A.simulation_cases, k);
    start = numel(failures);
    try
        pair = struct();
        for policy = {'FIFO','SUB'}
            pol = policy{1}; cfg = merge_cfg(c.cfg); cfg.policy = pol;
            r = aoi_simulate(cfg); pair.(pol) = r;
            exp = c.expected.(pol);
            if isfield(exp, 'metrics')
                pts = fieldnames(exp.metrics);
                for q = 1:numel(pts)
                    point = pts{q};
                    check_metrics(r.metrics.(point), exp.metrics.(point), [c.id '/' pol '/' point]);
                end
            end
            if isfield(exp, 'final_state')
                same(r.final_state, exp.final_state, [c.id '/' pol '/estado final']);
            end
            if isfield(exp, 'deliveries')
                pts = fieldnames(exp.deliveries);
                for q = 1:numel(pts)
                    same(r.deliveries.(pts{q}), exp.deliveries.(pts{q}), [c.id '/' pol '/entregas ' pts{q}]);
                end
            end
            if isfield(exp, 'delivery_formula')
                pts=fieldnames(exp.delivery_formula);
                for q=1:numel(pts)
                    pt=pts{q};f=exp.delivery_formula.(pt);
                    offset=(int64(0):int64(f.total-1))';
                    wanted=[int64(f.first_delivery_tick)+offset*int64(f.step_tick), ...
                            int64(f.first_generated_tick)+offset*int64(f.step_tick)];
                    same(r.deliveries.(pt),wanted,[c.id '/' pol '/formula entregas ' pt]);
                end
            end
            if isfield(exp, 'counters')
                stages = fieldnames(exp.counters);
                for q = 1:numel(stages)
                    st = stages{q}; fs = fieldnames(exp.counters.(st));
                    for z = 1:numel(fs)
                        same(r.counters.(st).(fs{z}), exp.counters.(st).(fs{z}), [c.id '/' pol '/contador ' st '.' fs{z}]);
                    end
                end
            end
        end
        aoi_compare_policies(pair.FIFO, pair.SUB);
        checks = checks + 1;
        cache.(c.id) = pair;
    catch err
        failures{end+1} = [c.id ': ' err.message];
    end
    close_group(c.id, start);
end

for k = 1:numel(A.trace_cases)
    c = item(A.trace_cases,k); start = numel(failures);
    try
        for policy = {'FIFO','SUB'}
            pol = policy{1}; cfg = merge_cfg(c.cfg); cfg.policy = pol;
            cfg.record_trace = true;
            r = aoi_simulate(cfg);
            same(numel(r.trace), numel(c.events), [c.id '/' pol '/numero de eventos']);
            for q = 1:min(numel(r.trace), numel(c.events))
                e = item(c.events,q); got = r.trace(q);
                prefix = sprintf('%s/%s/evento %d', c.id,pol,q);
                check_trace_event(got,e,pol,prefix);
            end
            % Diagnosticos externos, derivados dos eventos manuais no JSON.
            d = [];
            for q=1:numel(A.trace_diagnostics)
                candidate=item(A.trace_diagnostics,q);
                if strcmp(candidate.id,c.id),d=candidate;break;end
            end
            if isempty(d),error('aoi:UnknownTraceFixture','Diagnostico ausente: %s.',c.id);end
            names = fieldnames(d.coincidences);
            for q=1:numel(names)
                same(r.coincidences.(names{q}),d.coincidences.(names{q}),[c.id '/' pol '/coincidencia ' names{q}]);
            end
            names = fieldnames(d.gaps);
            for q=1:numel(names)
                same(r.gaps.(names{q}),d.gaps.(names{q}),[c.id '/' pol '/folga ' names{q}]);
            end
            names=fieldnames(d.diagnostics);
            for q=1:numel(names)
                same(r.diagnostics.(names{q}),d.diagnostics.(names{q}),[c.id '/' pol '/diagnostico ' names{q}]);
            end
            % O registro de coincidencias conserva TODAS as transicoes do
            % horario, ainda que o traco geral esteja desligado.
            same(numel(r.coincidence_log),numel(d.coincidence_groups),[c.id '/' pol '/grupos de coincidencias']);
            ids=[];
            for q=1:numel(d.coincidence_groups)
                g=item(d.coincidence_groups,q);log=r.coincidence_log(q);
                names={'t_tick','PB','AP','GA','GA_full','first_event_id','last_event_id'};
                for z=1:numel(names)
                    same(log.(names{z}),g.(names{z}),[c.id '/' pol '/grupo ' num2str(q) '/' names{z}]);
                end
                same(log.before,g.(pol).before,[c.id '/' pol '/estado antes do grupo']);
                same(log.after_group,g.(pol).after_group,[c.id '/' pol '/estado depois do grupo']);
                ids=[ids,g.first_event_id:g.last_event_id]; %#ok<AGROW>
            end
            same(numel(r.coincidence_trace),numel(ids),[c.id '/' pol '/transicoes de coincidencias']);
            for q=1:min(numel(r.coincidence_trace),numel(ids))
                check_trace_event(r.coincidence_trace(q),item(c.events,ids(q)+1),pol, ...
                    sprintf('%s/%s/coincidencia evento %d',c.id,pol,ids(q)));
            end
            cfg.record_trace=false;cfg.trace_until_tick=0;
            without_trace=aoi_simulate(cfg);
            truth(isempty(without_trace.trace),[c.id '/' pol '/traco geral desligado']);
            truth(isequaln(without_trace.coincidence_trace,r.coincidence_trace),[c.id '/' pol '/transicoes preservadas sem traco geral']);
            truth(isequaln(without_trace.coincidence_log,r.coincidence_log),[c.id '/' pol '/grupos preservados sem traco geral']);
        end
    catch err
        failures{end+1} = [c.id ': ' err.message];
    end
    close_group(['traco_' c.id],start);
end

for k = 1:numel(A.metric_cases)
    c = item(A.metric_cases,k); start = numel(failures);
    try
        cfg = merge_cfg(c.cfg);
        for policy = {'FIFO','SUB'}
            pol = policy{1}; m = aoi_metrics(int64(c.deliveries.(pol)),cfg);
            check_metrics(m,c.expected.(pol),[c.id '/' pol]);
        end
    catch err
        failures{end+1} = [c.id ': ' err.message];
    end
    close_group(c.id,start);
end

start = numel(failures);
try
    ids = {'V4_TA0500','V4_TA1000'};
    for policy = {'FIFO','SUB'}
        pol=policy{1};
        for point = {'A','P','C'}
            pt=point{1};
            same(cache.(ids{1}).(pol).deliveries.(pt),cache.(ids{2}).(pol).deliveries.(pt),['V4 fluxo ' pol '/' pt]);
        end
    end
catch err, failures{end+1}=['V4 comparacao: ' err.message]; end
close_group('V4_fluxos_identicos',start);

start = numel(failures);
try
    % As quatro classes esgotam os casos, inclusive o bilateral antes omitido.
    samples = [0 0; .05 -.05; -.06 -.07; .06 .07; .07 .01; -.05555 .05555];
    labels = {'abaixo_limiar','abaixo_limiar','bilateral_mesmo_sinal', ...
              'bilateral_mesmo_sinal','unilateral','bilateral_sinais_opostos'};
    for q=1:size(samples,1)
        got=aoi_classify_response(samples(q,1),samples(q,2),.05);
        if isstruct(got), got=got.class; end
        truth(strcmp(got,labels{q}),sprintf('classe de sensibilidade %d',q));
    end
    plan=aoi_protocol_manifest(10);
    same(plan.total,574,'total previsto quando K=10');
    plan0=aoi_protocol_manifest(0);
    same(plan0.total,554,'total calculado quando K=0');
catch err, failures{end+1}=['diagnosticos: ' err.message]; end
close_group('classificacao_e_plano',start);

start=numel(failures);
try
    badfields={'p_tick','TA_tick','phiB_tick','t1_tick'};
    badvalues={0,1250.5,1000,1000000001};
    for q=1:numel(badfields)
        cfg=aoi_default_config(); cfg.(badfields{q})=badvalues{q}; rejected=false;
        try, aoi_validate_config(cfg); catch, rejected=true; end
        truth(rejected,['rejeita entrada ' badfields{q}]);
    end
    cfg=aoi_default_config(); cfg.policy='LCFS'; rejected=false;
    try, aoi_validate_config(cfg); catch, rejected=true; end
    truth(rejected,'rejeita politica desconhecida');
    cfg=aoi_default_config();cfg.tauA_tick=cfg.TA_tick;
    expect_error(@()aoi_validate_config(cfg),'aoi:InvalidLink','tauA igual a TA');
    cfg=aoi_default_config();cfg.tauB_tick=cfg.TB_tick+1;
    expect_error(@()aoi_validate_config(cfg),'aoi:InvalidLink','tauB maior que TB');
    cfg=aoi_default_config();cfg.phiB_tick=-1;
    expect_error(@()aoi_validate_config(cfg),'aoi:InvalidInteger','fase negativa');
    cfg=aoi_default_config();cfg.I_tick=999;
    expect_error(@()aoi_validate_config(cfg),'aoi:InvalidTimeUnit','I diferente de 1000');
    cfg=aoi_default_config();cfg.t0_tick=cfg.t1_tick;
    expect_error(@()aoi_validate_config(cfg),'aoi:InvalidWindow','t0 igual a t1');
    cfg=aoi_default_config();cfg.t0_tick=cfg.t1_tick+1;
    expect_error(@()aoi_validate_config(cfg),'aoi:InvalidWindow','t0 maior que t1');
    cfg=aoi_default_config(); cfg.t0_tick=0;cfg.t1_tick=3000;cfg.L_tick=[0 1000];
    m=aoi_metrics(int64([1100 0;2100 1000]),cfg);
    truth(~m.valid_window && isnan(m.mean_I),'janela inicialmente sem informacao sinalizada');
    cfg.t0_tick=2000; cfg.t1_tick=2500;
    m=aoi_metrics(int64([1100 0]),cfg);
    truth(m.valid_window && isnan(m.peak_mean_I) && m.peak_count==0,'sem renovacoes tem pico indefinido');
    % Entrega antiga em 2500 nao renova u=1000. Na janela [1000,4000],
    % os quatro segmentos tem 2*area = 1250000+2000000+1750000+3000000.
    % Picos somente em 1500 e 3000: 1500+2000 ticks. Idade>1000 por
    % 500+500+500+1000=2500 ticks; nunca acima de 2000 por duracao positiva.
    cfg.t0_tick=1000;cfg.t1_tick=4000;cfg.L_tick=[1000 2000 3000];
    old=aoi_metrics(int64([500 0;1500 1000;2500 500;3000 2000]),cfg);
    clean=aoi_metrics(int64([500 0;1500 1000;3000 2000]),cfg);
    truth(isequaln(old,clean),'entrega antiga nao altera metricas nem renovacoes');
    same(old.area2_tick2,8000000,'entrega antiga: area exata');
    same(old.exceed_ticks,[2500 0 0],'entrega antiga: excedencias exatas');
    same(old.peak_sum_tick,3500,'entrega antiga: soma dos picos');
    same(old.peak_count,2,'entrega antiga: numero de picos');
    same(old.renewals,2,'entrega antiga: numero de renovacoes');
    same(old.last_generated_tick,2000,'entrega antiga: ultima geracao');
    truth(old.valid_window && old.defined_ticks==3000 && ...
        abs(old.mean_I-4/3)<=1e-9 && old.peak_mean_I==1.75 && ...
        old.supremum_I==2 && old.age_final_I==2,'entrega antiga: medias e limites');
    empty=aoi_metrics(zeros(0,2,'int64'),cfg);
    truth(~empty.valid_window && isnan(empty.mean_I) && all(isnan(empty.E)) && ...
        isnan(empty.peak_mean_I) && isnan(empty.supremum_I) && ...
        isnan(empty.age_final_I),'janela sem entregas: metricas indefinidas');
    truth(empty.last_generated_tick==-1 && empty.defined_ticks==0 && ...
        empty.renewals==0 && empty.peak_count==0 && empty.area2_tick2==0 && ...
        all(empty.exceed_ticks==0),'janela sem entregas: acumuladores vazios');
    % Mesma execucao, mesmo traco e mesmas metricas.
    cfg=aoi_default_config();cfg.t0_tick=3000;cfg.t1_tick=9600;cfg.record_trace=true;cfg.trace_until_tick=9600;
    one=aoi_simulate(cfg);two=aoi_simulate(cfg);
    truth(isequaln(one,two),'reprodutibilidade deterministica');
catch err, failures{end+1}=['entradas e limites: ' err.message]; end
close_group('entradas_fronteiras_reprodutibilidade',start);

start=numel(failures);
try
    pair=cache.V7;
    expect_error(@()aoi_compare_policies(pair.SUB,pair.FIFO), ...
        'aoi:InvalidPair','par com rotulos invertidos');
    adulterated=pair.SUB;
    adulterated.deliveries.C(3,2)=int64(1999);
    expect_error(@()aoi_compare_policies(pair.FIFO,adulterated), ...
        'aoi:PolicyComparisonFailed','geracao adulterada abaixo de FIFO');
    truth(pair.FIFO.L_range_exceeded && pair.SUB.L_range_exceeded,'V7 sinaliza grade L curta');
    cfg=pair.FIFO.cfg;cfg.L_tick=int64([4000 6000 8000]);
    wide=aoi_simulate(cfg);
    truth(~wide.L_range_exceeded,'V7 com grade L ampla sem sinalizacao');
    cfg.L_tick=int64(7600);
    equal_limit=aoi_simulate(cfg);
    truth(~equal_limit.L_range_exceeded,'supremo igual ao maior L nao excede grade');
catch err,failures{end+1}=['pares e faixa L: ' err.message];end
close_group('pares_invalidos_e_faixa_L',start);

report=struct('schema_version',2,'runtime',runtime,'executed_at',provenance.executed_at, ...
    'code_version',provenance.code_version,'specification',provenance.spec_version, ...
    'fixture_version',J.metadata.versao,'source_sha256',provenance.source_sha256, ...
    'fixture_sha256',provenance.fixture_sha256,'provenance',provenance,'output_directory',outdir,'checks',checks, ...
    'groups',{groups},'failures',{failures},'passed',isempty(failures),'elapsed_seconds',toc);
aoi_write_json(fullfile(outdir,'verificacao_semana3.json'),report);
fid=fopen(fullfile(outdir,'verificacao_semana3.txt'),'w');
if fid<0, error('aoi:Output','Nao foi possivel salvar o relatorio de texto.'); end
fprintf(fid,'Runtime: %s\nExecutado em: %s\nCodigo: %s\nEspecificacao: %s\nFixture: %s\nSHA256 fontes: %s\nSHA256 fixture: %s\nConferencias: %d\nFalhas: %d\n', ...
    runtime,provenance.executed_at,provenance.code_version,provenance.spec_version, ...
    J.metadata.versao,provenance.source_sha256,provenance.fixture_sha256,checks,numel(failures));
for q=1:numel(groups), fprintf(fid,'%s\n',groups{q}); end
for q=1:numel(failures),fprintf(fid,'FALHA: %s\n',failures{q});end
fclose(fid);
fprintf('Conferencias: %d; falhas: %d\n',checks,numel(failures));
if ~isempty(failures)
    for q=1:numel(failures),fprintf(2,'FALHA: %s\n',failures{q});end
    error('aoi:VerificationFailed','Verificacao reprovada. Consulte %s.',fullfile(outdir,'verificacao_semana3.txt'));
end

    function expect_error(fun,identifier,label)
        got='';
        try,fun();catch err,got=err.identifier;end
        truth(strcmp(got,identifier),[label ': esperado ' identifier ', recebido ' got]);
    end
    function check_trace_event(got,e,pol,prefix)
        same(got.event_id,e.event_id,[prefix '/id']);
        same(got.t_tick,e.t_tick,[prefix '/tick']);
        truth(strcmp(got.event,e.event),[prefix '/ordem']);
        p=e.(pol);
        names={'before','after','counters_before','counters_after', ...
            'window_counters_before','window_counters_after','discarded_seq'};
        for kk=1:numel(names)
            same(got.(names{kk}),p.(names{kk}),[prefix '/' names{kk}]);
        end
        truth(strcmp(got.discard_reason,p.discard_reason),[prefix '/motivo de descarte']);
        occupied=int64([sum(got.after(1:2)>=0);sum(got.after(3:4)>=0);sum(got.after(5:6)>=0)]);
        residual=got.counters_after(:,1)-got.counters_after(:,2)-got.counters_after(:,3)-occupied;
        same(residual,p.balance_residual_after,[prefix '/balanco total']);
        residual=got.window_counters_after(:,1)-got.window_counters_after(:,2)-got.window_counters_after(:,3) ...
            -occupied+int64(p.occupied_at_t0(:));
        same(residual,p.window_balance_residual_after,[prefix '/balanco de janela']);
    end
    function same(got,exp,label)
        checks=checks+1;
        if ~isequal(size(got),size(exp)) && ~(isvector(got)&&isvector(exp)&&numel(got)==numel(exp))
            failures{end+1}=[label ': dimensoes divergentes']; return;
        end
        if any(~isfinite(double(got(:)))) || any(double(got(:))~=fix(double(got(:)))) || ~isequal(int64(got(:)),int64(exp(:)))
            failures{end+1}=[label ': valores inteiros divergentes'];
        end
    end
    function truth(ok,label)
        checks=checks+1;if ~all(ok(:)),failures{end+1}=label;end
    end
    function close_group(id,start_n)
        if numel(failures)==start_n, status='PASS'; else,status='FAIL';end
        line=[status ' ' id];groups{end+1}=line;fprintf('%s\n',line);
    end
    function check_metrics(got,exp,prefix)
        names=fieldnames(exp);
        for ii=1:numel(names)
            key=names{ii};v=exp.(key); label=[prefix '/' key];
            if ~isfield(got,key),truth(false,[label ': campo ausente']);continue;end
            if isstruct(v) && isfield(v,'num')
                vals=zeros(size(v));
                for jj=1:numel(v),vals(jj)=double(v(jj).num)/double(v(jj).den);end
                actual=got.(key);
                truth(numel(actual)==numel(vals) && all(abs(double(actual(:))-vals(:))<=1e-9),label);
            elseif iscell(v) && ~isempty(v) && isstruct(v{1}) && isfield(v{1},'num')
                vals=cellfun(@(x)double(x.num)/double(x.den),v);
                actual=got.(key);
                truth(numel(actual)==numel(vals) && all(abs(double(actual(:))-vals(:))<=1e-9),label);
            elseif isnumeric(v) || islogical(v)
                same(got.(key),v,label);
            else
                truth(false,[label ': tipo inesperado na referencia JSON']);
            end
        end
    end
end

function c=merge_cfg(patch)
c=aoi_default_config();keys=fieldnames(patch);
for j=1:numel(keys),c.(keys{j})=patch.(keys{j});end
end

function x=item(a,k)
if iscell(a),x=a{k};else,x=a(k);end
end
