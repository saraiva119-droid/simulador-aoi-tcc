function report = run_week4_preflight(outdir)
%RUN_WEEK4_PREFLIGHT Confere semana4-1.0 sem executar o piloto ou a grade.
% Na raiz do pacote: run_week4_preflight
% Salva uma pasta exclusiva e um ZIP com planejamento, testes negativos,
% selftest e integracao curta das consolidacoes de p, fase e horizonte.
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'matlab'));
if nargin < 1, outdir = ''; end
initial = aoi_provenance();
outdir = aoi_prepare_output_dir(outdir,'preflight_semana4');
report = struct('status','running','scope','Preflight only; no scientific pilot or grid.', ...
    'execution',initial,'output_directory',outdir,'completed_stages',{{}}, ...
    'scientific_pilot_executed',false,'full_grid_executed',false);
aoi_write_json(fullfile(outdir,'proveniencia.json'),initial);
aoi_write_json(fullfile(outdir,'preflight_started.json'),report);
fprintf('Conferencia da semana 4 | %s\nSaida: %s\n',initial.runtime,outdir);
try
    p = run_protocol_checks();
    aoi_write_json(fullfile(outdir,'verificacao_plano.json'),p);
    report.completed_stages{end+1} = 'protocol_checks';
    q = run_pilot_checks();
    aoi_write_json(fullfile(outdir,'verificacao_piloto_config.json'),q);
    report.completed_stages{end+1} = 'pilot_checks';
    [~, validation] = aoi_pilot_plan();
    aoi_write_json(fullfile(outdir,'validacao_piloto.json'),validation);
    report.pilot_inputs = pilot_inputs(root);
    s = run_protocol('selftest',fullfile(outdir,'selftest'));
    report.completed_stages{end+1} = 'selftest';
    t = run_protocol('integration',fullfile(outdir,'integration'));
    report.completed_stages{end+1} = 'integration';
    final = aoi_provenance();
    if ~strcmp(initial.source_sha256,final.source_sha256) || ...
            ~isequal(report.pilot_inputs,pilot_inputs(root))
        error('aoi:SourceChanged','O codigo ou a configuracao mudou durante os testes.');
    end
    report.status = 'passed';
    report.execution_final = final;
    report.sources_unchanged = true;
    report.plan_checks = p.checks;
    report.pilot_config_checks = q.checks;
    report.selftest_runs = s.executed_runs;
    report.integration_runs = t.executed_runs;
    report.native_matlab = ~exist('OCTAVE_VERSION','builtin');
    report.native_gate_satisfied = logical(report.native_matlab);
    report.full_suite_executed = false;
    aoi_write_json(fullfile(outdir,'preflight_status.json'),report);
catch err
    report.status = 'failed';
    report.error_identifier = err.identifier;
    report.error_message = err.message;
    if exist(fullfile(outdir,'preflight_status.json'),'file')
        aoi_write_json(fullfile(outdir,'preflight_failure.json'),report);
    else
        aoi_write_json(fullfile(outdir,'preflight_status.json'),report);
    end
    fprintf(2,'Falha. Preserve e envie a pasta: %s\n',outdir);
    rethrow(err);
end
archive = [outdir '.zip'];
if exist(archive,'file'), error('aoi:OutputExists','ZIP de saida ja existe.'); end
zip(archive,{'*'},outdir);
fprintf('\nTestes concluidos; piloto e grade NAO executados.\nEnvie: %s\n',archive);
end

function records = pilot_inputs(root)
paths = {'protocolo_piloto/configuracoes_piloto.csv','protocolo_piloto/plano_piloto.json'};
records = repmat(struct('path','','sha256',''),2,1);
for k=1:2
    f = fullfile(root,strrep(paths{k},'/',filesep));
    b=aoi_read_binary_file(f,'aoi:PilotInputRead');
    records(k)=struct('path',paths{k},'sha256',aoi_sha256_bytes(b));
end
end
