function [tasks,validation] = aoi_pilot_plan(csv_path,json_path)
%AOI_PILOT_PLAN Valida CSV, JSON e plano canonico antes de qualquer simulacao.
% A selecao tem oito pares originais e duas perturbacoes de fase do C048.
% Nenhum parametro de execucao e inferido silenciosamente de uma divergencia:
% os dois arquivos precisam concordar entre si E com aoi_protocol_plan.
root = fileparts(fileparts(mfilename('fullpath')));
if nargin < 1 || isempty(csv_path)
    csv_path = fullfile(root,'protocolo_piloto','configuracoes_piloto.csv');
end
if nargin < 2 || isempty(json_path)
    json_path = fullfile(root,'protocolo_piloto','plano_piloto.json');
end
checks = 0;
csv_bytes = read_bytes(csv_path);
json_bytes = read_bytes(json_path);
try
    J = jsondecode(native2unicode(json_bytes','UTF-8'));
catch err
    error('aoi:PilotInput','JSON do piloto invalido: %s',err.message);
end
require(isstruct(J) && isscalar(J),'JSON deve ser objeto escalar');
top = {'status','document_version','code_reference','source_sha256', ...
    'spec_version','fixture_version','pair_count','run_count','baseline_pairs', ...
    'additional_phase_pairs','pairs','scope','t0_I','t1_I','main_grid_formula', ...
    'K_not_inferred_from_pilot','pilot_execution_implemented', ...
    'scientific_pilot_executed','requires_new_source_hash_if_new_matlab_driver_added'};
for j = 1:numel(top)
    require(isfield(J,top{j}),['metadado obrigatorio: ' top{j}]);
end
execution = aoi_provenance();
plan = aoi_protocol_plan();
require(text_is(J.status,'planned_not_executed'),'status declarativo do protocolo');
require(text_is(J.document_version,'piloto_protocolo_1.1'),'versao documental');
require(text_is(J.code_reference,plan.code_version),'versao de codigo');
require(text_is(J.source_sha256,execution.source_sha256),'hash das fontes atuais');
require(text_is(J.spec_version,execution.spec_version),'versao de especificacao');
require(text_is(J.fixture_version,execution.fixture_version),'versao das referencias');
require(integer_is(J.pair_count,10),'dez pares');
require(integer_is(J.run_count,20),'vinte execucoes');
require(integer_is(J.baseline_pairs,8),'oito pares originais');
require(integer_is(J.additional_phase_pairs,2),'dois pares adicionais de fase');
require(integer_is(J.t0_I,1000) && integer_is(J.t1_I,11000),'janela normal do piloto');
require(text_is(J.main_grid_formula,'554 + 2K'),'formula da campanha principal');
require(logical_is(J.K_not_inferred_from_pilot,true),'K nao inferido do piloto');
require(logical_is(J.pilot_execution_implemented,true),'executor do piloto implementado');
require(logical_is(J.scientific_pilot_executed,false),'protocolo nao declara resultados');
require(logical_is(J.requires_new_source_hash_if_new_matlab_driver_added,true), ...
    'alteracoes de fonte exigem hash atualizado');
require(ischar(J.scope) && isrow(J.scope) && ~isempty(strtrim(J.scope)), ...
    'escopo explicito');

ids = {'C001','C002','C047','C048','C023','C024','C015','C016', ...
    'C048_phaseminus','C048_phaseplus'};
groups = {'P01','P01','P02','P02','P03','P03','P04','P04','P02_phase','P02_phase'};
tasks = repmat(plan.base_pairs(1),10,1);
for k = 1:8
    ix = find(strcmp({plan.base_pairs.pair_id},ids{k}));
    require(numel(ix)==1,['original unico no plano: ' ids{k}]);
    tasks(k) = plan.base_pairs(ix);
end
require(text_is(plan.designated_phase_base_id,'C048'),'caso de fase designado C048');
tasks(9) = tasks(4);
tasks(9).pair_id = ids{9}; tasks(9).family = 'phaseminus'; tasks(9).direction = -1;
tasks(9).cfg.phiB_tick = mod(tasks(9).cfg.phiB_tick-plan.sensitivity_phase_delta_tick, ...
    tasks(9).cfg.TB_tick);
ix = find(strcmp({plan.fixed_pairs.pair_id},ids{10}));
require(numel(ix)==1,'perturbacao positiva unica no plano');
tasks(10) = plan.fixed_pairs(ix);

fields = {'pilot_group','pair_id','base_id','family','TA_tick','TB_tick', ...
    'p_tick','phiB_tick','I_tick','tauA_tick','tauB_tick','phiA_tick', ...
    't0_tick','t1_tick','record_trace','L_start_tick','L_step_tick','L_initial_max_tick'};
header = [fields {'policy','run_id'}];
rows = read_csv(csv_bytes,header);
require(size(rows,1)==20,'CSV deve conter exatamente vinte linhas');
require(numel(unique(rows(:,20)))==20,'IDs de execucao CSV unicos');
require(isstruct(J.pairs) && numel(J.pairs)==10,'JSON deve conter exatamente dez pares');
require(isequal(sort(fieldnames(J.pairs)),sort(fields(:))),'schema dos pares JSON');
json_ids = {J.pairs.pair_id};
require(all(cellfun(@(s) ischar(s) && isrow(s),json_ids)),'IDs JSON textuais');
require(numel(unique(json_ids))==10,'IDs de pares JSON unicos');
require(isequal(sort(json_ids(:)),sort(ids(:))),'selecao exata de pares JSON');
expected_run_ids = cell(20,1);
for k = 1:10
    c = aoi_validate_config(tasks(k).cfg);
    require(c.I_tick==1000 && c.t0_tick==1000000 && c.t1_tick==11000000, ...
        ['horizonte e unidade canonicos: ' ids{k}]);
    require(~c.record_trace && c.trace_until_tick==0,'trace detalhado desativado');
    require(isequal(c.L_tick,int64(0:250:16000)),'faixa inicial L canonica');
    require(text_is(c.policy,'FIFO'),'configuracao do par usa politica inicial FIFO');
    tasks(k).cfg = c;
    p = J.pairs(find(strcmp(json_ids,ids{k}),1));
    expected = {groups{k},tasks(k).pair_id,tasks(k).base_id,tasks(k).family, ...
        c.TA_tick,c.TB_tick,c.p_tick,c.phiB_tick,c.I_tick,c.tauA_tick,c.tauB_tick, ...
        c.phiA_tick,c.t0_tick,c.t1_tick,c.record_trace,c.L_tick(1), ...
        c.L_tick(2)-c.L_tick(1),c.L_tick(end)};
    for f = 1:numel(fields)
        actual = p.(fields{f}); want = expected{f};
        if ischar(want)
            ok = text_is(actual,want);
        elseif islogical(want)
            ok = logical_is(actual,want);
        else
            ok = integer_is(actual,want);
        end
        require(ok,['JSON vs plano: ' ids{k} '.' fields{f}]);
    end
    ix = find(strcmp(rows(:,2),ids{k}));
    require(numel(ix)==2,['duas linhas CSV para ' ids{k}]);
    require(sum(strcmp(rows(ix,19),'FIFO'))==1 && sum(strcmp(rows(ix,19),'SUB'))==1, ...
        ['um FIFO e um SUB para ' ids{k}]);
    for q = 1:2
        r = ix(q);
        for f = 1:numel(fields)
            want = p.(fields{f}); token = rows{r,f};
            if f <= 4
                ok = text_is(token,want);
            elseif f == 15
                ok = any(strcmpi(token,{'true','false'})) && ...
                    logical_is(want,strcmpi(token,'true'));
            else
                ok = ~isempty(regexp(token,'^[0-9]+$','once')) && ...
                    integer_is(str2double(token),want);
            end
            require(ok,['CSV vs JSON: ' ids{k} '.' fields{f}]);
        end
        require(strcmp(rows{r,20},[ids{k} '_' rows{r,19}]), ...
            ['ID de execucao compativel com par e politica: ' ids{k}]);
    end
    expected_run_ids{2*k-1} = [ids{k} '_FIFO'];
    expected_run_ids{2*k} = [ids{k} '_SUB'];
end
require(isequal(sort(rows(:,20)),sort(expected_run_ids)),'vinte IDs previstos exatos');
validation = struct('status','passed','checks',checks,'failures',{{}}, ...
    'simulation_runs',0,'pair_count',10,'run_count',20,'scientific_pilot_executed',false, ...
    'full_grid_executed',false,'csv_path',csv_path,'json_path',json_path, ...
    'csv_sha256',aoi_sha256_bytes(csv_bytes),'json_sha256',aoi_sha256_bytes(json_bytes), ...
    'source_sha256',execution.source_sha256,'code_version',plan.code_version, ...
    'expected_run_ids',{expected_run_ids}, ...
    'scope','CSV and JSON cross-checked against the canonical protocol; zero simulations.');

    function require(condition,label)
        checks = checks+1;
        if ~condition
            error('aoi:PilotConfigMismatch','Piloto rejeitado antes da simulacao: %s.',label);
        end
    end
end

function bytes = read_bytes(path)
if isstring(path) && isscalar(path), path = char(path); end
if ~ischar(path) || ~isrow(path)
    error('aoi:PilotInput','O caminho deve ser texto escalar.');
end
bytes = aoi_read_binary_file(path,'aoi:PilotInput');
end

function rows = read_csv(bytes,header)
% Schema controlado: campos ASCII sem virgula interna ou aspas, numeros inteiros.
text = native2unicode(bytes','UTF-8');
lines = regexp(text,'\r\n|\n|\r','split');
if ~isempty(lines) && isempty(lines{end}), lines(end) = []; end
if isempty(lines) || ~strcmp(lines{1},strjoin(header,','))
    error('aoi:PilotInput','Cabecalho CSV divergente do schema esperado.');
end
rows = cell(numel(lines)-1,numel(header));
for k = 2:numel(lines)
    if isempty(lines{k}) || any(lines{k}=='"')
        error('aoi:PilotInput','Linha CSV vazia ou com aspas nao previstas: %d.',k);
    end
    tokens = strsplit(lines{k},',','CollapseDelimiters',false);
    if numel(tokens)~=numel(header)
        error('aoi:PilotInput','Numero de campos CSV divergente na linha %d.',k);
    end
    rows(k-1,:) = tokens;
end
end

function ok = text_is(actual,expected)
ok = ischar(actual) && isrow(actual) && strcmp(actual,expected);
end

function ok = integer_is(actual,expected)
ok = isnumeric(actual) && isreal(actual) && isscalar(actual) && ...
    isfinite(actual) && actual==fix(actual) && abs(double(actual))<=flintmax && ...
    double(actual)==double(expected);
end

function ok = logical_is(actual,expected)
ok = islogical(actual) && isscalar(actual) && actual==expected;
end
