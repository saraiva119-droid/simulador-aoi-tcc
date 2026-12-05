function report = run_pilot_checks()
%RUN_PILOT_CHECKS Confere a selecao e rejeita mutacoes; nao simula trajetorias.
% Os arquivos alterados sao copias temporarias. As fontes e o protocolo
% distribuido permanecem intactos, inclusive quando uma verificacao falha.
root = fileparts(fileparts(mfilename('fullpath')));
csv_path = fullfile(root,'protocolo_piloto','configuracoes_piloto.csv');
json_path = fullfile(root,'protocolo_piloto','plano_piloto.json');
[tasks,validation] = aoi_pilot_plan(csv_path,json_path);
checks = 0; cases = cell(0,2); negative_count = 0;
check(strcmp(validation.status,'passed'),'protocolo original aprovado');
check(validation.simulation_runs==0,'validacao sem simulacoes');
check(numel(tasks)==10 && validation.run_count==20,'dez pares e vinte execucoes');
plan = aoi_protocol_plan();
check(isequal(sort(fieldnames(tasks)),sort(fieldnames(plan.fixed_pairs))), ...
    'schema de tarefa compartilhado com executor principal');
ids = {'C001','C002','C047','C048','C023','C024','C015','C016', ...
    'C048_phaseminus','C048_phaseplus'};
check(isequal({tasks.pair_id},ids),'ordem canonica dos dez pares');
check(tasks(9).cfg.phiB_tick==499 && tasks(10).cfg.phiB_tick==501, ...
    'perturbacoes de fase de um tick');
check(tasks(9).direction==-1 && tasks(10).direction==1, ...
    'sentidos de perturbacao de fase');
check(numel(unique(validation.expected_run_ids))==20,'vinte IDs unicos');
for k = 1:numel(tasks)
    check(tasks(k).cfg.t0_tick==1000000 && tasks(k).cfg.t1_tick==11000000, ...
        'horizonte normal em cada par');
    check(isequal(tasks(k).cfg.L_tick,int64(0:250:16000)), ...
        'limites iniciais iguais em cada par');
end
J = jsondecode(fileread(json_path));
lines = regexp(fileread(csv_path),'\r\n|\n|\r','split');
if isempty(lines{end}), lines(end) = []; end
C = cell(numel(lines),20);
for k = 1:numel(lines)
    C(k,:) = strsplit(lines{k},',','CollapseDelimiters',false);
end
work = tempname();
[made,message] = mkdir(work);
if ~made, error('aoi:PilotTestSetup','Falha ao criar pasta temporaria: %s',message); end
cleanup = onCleanup(@() rmdir(work,'s'));

% Regressao de EOF: arquivos vazios, de um byte e maiores que um bloco.
lengths = [0 1 257 65539];
for n = lengths
    expected_bytes = uint8(mod((0:n-1)',256));
    binary_path = fullfile(work,sprintf('binary_%d.bin',n));
    fid = fopen(binary_path,'wb');
    if fid < 0, error('aoi:PilotTestSetup','Falha ao criar arquivo binario.'); end
    count = fwrite(fid,expected_bytes,'uint8'); closed = fclose(fid);
    if count ~= n || closed ~= 0
        error('aoi:PilotTestSetup','Falha ao preparar arquivo binario.');
    end
    check(isequal(aoi_read_binary_file(binary_path),expected_bytes), ...
        sprintf('leitura binaria completa de %d bytes',n));
end
invalid_paths = {fullfile(work,'arquivo_inexistente.bin'),42};
for k = 1:numel(invalid_paths)
    rejected = false;
    try
        aoi_read_binary_file(invalid_paths{k});
    catch err
        rejected = strcmp(err.identifier,'aoi:BinaryRead');
        if ~rejected, rethrow(err); end
    end
    check(rejected,'falha real de entrada binaria rejeitada');
end

% Divergencias isoladas CSV/JSON, incluindo IDs e tipos.
q = C; q{2,5} = '751'; reject('CSV parametro alterado',q,J);
q = C; q(3,:) = q(2,:); reject('CSV linha e run ID duplicados',q,J);
q = C; q{2,20} = 'C001_SUB'; reject('CSV run ID divergente',q,J);
q = C; q{3,19} = 'FIFO'; reject('CSV politica repetida',q,J);
q = C; q{2,19} = 'LIFO'; reject('CSV politica nao prevista',q,J);
q = C; q{2,15} = '0'; reject('CSV booleano numerico nao previsto',q,J);
q = C; q{2,5} = '750.5'; reject('CSV tempo fracionario',q,J);
q = C; q{2,5} = ''; reject('CSV campo numerico vazio',q,J);
q = C; q{1,5} = 'TA'; reject('CSV cabecalho alterado',q,J);
q = C(1:end-1,:); reject('CSV execucao ausente',q,J);
q = C; q(end+1,:) = q(end,:); reject('CSV execucao extra',q,J);
q = J; q.pairs(2).pair_id = q.pairs(1).pair_id;
reject('JSON par duplicado',C,q);
q = J; q.pairs(1).TA_tick = 751; reject('JSON parametro alterado',C,q);
q = J; q.pairs(1).I_tick = '1000'; reject('JSON numero como texto',C,q);
q = J; q.pairs(1).record_trace = 0; reject('JSON booleano como numero',C,q);
q = J; q.pairs(1).family = 'pminus'; reject('JSON familia alterada',C,q);
q = J; q.pairs(1).base_id = 'C003'; reject('JSON base divergente',C,q);
q = J; q.pairs = rmfield(q.pairs,'p_tick'); reject('JSON campo obrigatorio ausente',C,q);
q = J; q.pairs(1).unexpected = 1; reject('JSON campo de par nao previsto',C,q);
q = J; q.pairs = q.pairs(1:9); reject('JSON par ausente',C,q);

% CSV e JSON concordam entre si, mas divergem do protocolo aprovado.
q = J; c = C; q.pairs(1).TA_tick = 751; c(2:3,5) = {'751';'751'};
reject('Ambos alterados em TA contra plano canonico',c,q);
q = J; c = C; q.pairs(9).phiB_tick = 498; c(18:19,8) = {'498';'498'};
reject('Ambos alterados em fase contra plano canonico',c,q);
q = J; c = C; q.pairs(1).t1_tick = 21000000; c(2:3,14) = {'21000000';'21000000'};
reject('Ambos com horizonte ampliado nao previsto',c,q);
q = J; c = C; q.pairs(1).L_step_tick = 500; c(2:3,17) = {'500';'500'};
reject('Ambos com faixa L divergente',c,q);
q = J; c = C; q.pairs(1).record_trace = true; c(2:3,15) = {'True';'True'};
reject('Ambos com trace detalhado ativado',c,q);
q = J; c = C; q.pairs(1).I_tick = 2000; c(2:3,9) = {'2000';'2000'};
reject('Ambos com unidade de tempo divergente',c,q);
q = J; c = C; q.pairs(1).pilot_group = 'P99'; c(2:3,1) = {'P99';'P99'};
reject('Ambos com grupo divergente',c,q);

% Metadados bloqueiam rotulo falso de execucao e referencia de codigo antiga.
q = J; q.code_reference = 'semana3-1.1.1'; reject('Versao antiga',C,q);
q = J; q.source_sha256 = repmat('0',1,64); reject('Hash das fontes divergente',C,q);
q = J; q.document_version = 'piloto_protocolo_1.0'; reject('Versao documental antiga',C,q);
q = J; q.status = 'passed'; reject('Protocolo rotulado como resultado',C,q);
q = J; q.run_count = 22; reject('Contagem de execucoes divergente',C,q);
q = J; q.pair_count = 11; reject('Contagem de pares divergente',C,q);
q = J; q.baseline_pairs = 9; reject('Contagem de originais divergente',C,q);
q = J; q.additional_phase_pairs = 1; reject('Contagem de fases divergente',C,q);
q = J; q.t0_I = 0; reject('Metadado de janela divergente',C,q);
q = J; q.spec_version = '1.0'; reject('Especificacao divergente',C,q);
q = J; q.fixture_version = '1.0'; reject('Referencias divergentes',C,q);
q = J; q.pilot_execution_implemented = false; reject('Implementacao negada',C,q);
q = J; q.scientific_pilot_executed = true; reject('Execucao cientifica indevida',C,q);
q = J; q.K_not_inferred_from_pilot = false; reject('K inferido indevidamente',C,q);
q = J; q.main_grid_formula = '574'; reject('Total indevidamente fixado',C,q);
q = rmfield(J,'status'); reject('Metadado obrigatorio ausente',C,q);

% Reordenar declaracoes nao muda o plano; a identidade vem dos IDs.
reordered_csv = fullfile(work,'reordered.csv');
reordered_json = fullfile(work,'reordered.json');
write_csv(reordered_csv,[C(1,:);C(end:-1:2,:)]);
q = J; q.pairs = q.pairs(end:-1:1); aoi_write_json(reordered_json,q);
[same,reordered_validation] = aoi_pilot_plan(reordered_csv,reordered_json);
check(isequal(same,tasks),'ordem de entrada nao altera tarefas canonicas');
check(reordered_validation.simulation_runs==0,'reordenacao sem simulacoes');
report = struct('status','passed','checks',checks,'failures',{{}}, ...
    'simulation_runs',0,'scientific_pilot_executed',false,'full_grid_executed',false, ...
    'configuration_checks',validation.checks,'binary_read_checks',6,'negative_cases',negative_count, ...
    'negative_case_results',{cases},'configuration_validation',validation, ...
    'scope','Pilot selection and fail-fast mutation checks only; no scientific runs.');
fprintf('PILOTO/PLANO: %d conferencias; %d mutacoes rejeitadas; zero simulacoes.\n', ...
    checks,negative_count);

    function check(condition,label)
        checks = checks+1;
        if ~condition, error('aoi:PilotCheck','Falhou: %s.',label); end
    end

    function reject(label,c,q)
        negative_count = negative_count+1;
        stem = sprintf('negative_%02d',negative_count);
        cp = fullfile(work,[stem '.csv']); jp = fullfile(work,[stem '.json']);
        write_csv(cp,c); aoi_write_json(jp,q);
        rejected = false; identifier = '';
        try
            aoi_pilot_plan(cp,jp);
        catch err
            identifier = err.identifier;
            rejected = any(strcmp(identifier,{'aoi:PilotConfigMismatch','aoi:PilotInput'}));
            if ~rejected, rethrow(err); end
        end
        check(rejected,['rejeicao antes de simular: ' label]);
        cases(end+1,:) = {label,identifier};
    end
end

function write_csv(path,cells)
fid = fopen(path,'w');
if fid < 0, error('aoi:PilotTestSetup','Falha ao criar CSV temporario.'); end
try
    for k = 1:size(cells,1)
        if fprintf(fid,'%s\n',strjoin(cells(k,:),',')) < 0
            error('aoi:PilotTestSetup','Falha ao escrever CSV temporario.');
        end
    end
catch err
    fclose(fid); rethrow(err);
end
if fclose(fid) ~= 0, error('aoi:PilotTestSetup','Falha ao fechar CSV temporario.'); end
end
