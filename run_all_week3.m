%RUN_ALL_WEEK3 Executa a verificacao revisada em uma pasta exclusiva.
% Na raiz do pacote: run_all_week3
% Dentro de matlab: run(fullfile('..','run_all_week3.m'))
% O script encontra os caminhos pelo proprio arquivo; nao executa cd.
week3_root = fileparts(mfilename('fullpath'));
addpath(fullfile(week3_root,'matlab'));
week3_execution = aoi_provenance();
week3_output = aoi_prepare_output_dir('','semana3');
aoi_write_json(fullfile(week3_output,'proveniencia.json'),week3_execution);
week3_summary = struct('schema_version',1,'execution',week3_execution, ...
    'output_directory',week3_output,'passed',false,'completed_stages',{{}});
fprintf('Semana 3 revisada | %s\n',week3_execution.runtime);
fprintf('Resultados serao preservados em:\n%s\n',week3_output);
try
    week3_suite = run_week3_tests(fullfile(week3_output,'suite'));
    week3_summary.completed_stages{end+1} = 'suite';
    week3_phase = run_week3_phase_check(fullfile(week3_output,'faseB'));
    week3_summary.completed_stages{end+1} = 'faseB';
    week3_pair = run_week3_demo(fullfile(week3_output,'demo_V7'));
    week3_summary.completed_stages{end+1} = 'demo_V7';
    week3_final_source = aoi_provenance();
    if ~strcmp(week3_final_source.source_sha256,week3_execution.source_sha256)
        error('aoi:SourceChanged','O codigo ou a referencia mudou durante a execucao.');
    end
    week3_summary.suite_checks = week3_suite.checks;
    week3_summary.phase_checks = week3_phase.checks;
    week3_summary.suite_passed = week3_suite.passed;
    week3_summary.phase_passed = week3_phase.passed;
    week3_summary.source_unchanged = true;
    week3_summary.passed = week3_suite.passed && week3_phase.passed;
    week3_summary.finished_at = aoi_utc_now();
    aoi_write_json(fullfile(week3_output,'resumo_execucao_semana3.json'),week3_summary);
catch week3_error
    week3_summary.finished_at = aoi_utc_now();
    week3_summary.error_identifier = week3_error.identifier;
    week3_summary.error_message = week3_error.message;
    aoi_write_json(fullfile(week3_output,'resumo_falha_semana3.json'),week3_summary);
    fprintf(2,'A execucao falhou. Registros preservados em:\n%s\n',week3_output);
    rethrow(week3_error);
end
fprintf('\nConcluido: %d verificacoes da suite e %d de fase B.\n', ...
    week3_suite.checks,week3_phase.checks);
fprintf('Envie ao coorientador a pasta inteira:\n%s\n',week3_output);
