function manifest = aoi_protocol_manifest(K)
%AOI_PROTOCOL_MANIFEST Conta as execuções previstas, sem executar a grade.
% K conta configurações originais com término de P / oportunidade de B
% coincidentes. Outros empates e execuções individuais não entram em K.
if nargin < 1
    K = [];
end
if ~isempty(K) && (~isnumeric(K) || ~isreal(K) || ~isscalar(K) || ...
        ~isfinite(K) || K ~= fix(K) || K < 0 || K > 90)
    error('aoi:InvalidK', 'K deve ser um inteiro entre 0 e 90, ou vazio.');
end
manifest = struct();
manifest.base_configurations = 90;
manifest.policies = 2;
manifest.main_runs = 180;
manifest.processing_sensitivity_runs = 360;
manifest.horizon_runs = 12;
manifest.phase_positive_designated_runs = 2;
manifest.K = K;
manifest.total_formula = '554 + 2*K';
manifest.total_excludes = 'Casos de verificação V1-V7 e diagnósticos pequenos';
manifest.K_definition = ['Número de configurações originais com término de P / ' ...
    'oportunidade de B coincidentes; fases originais; duas políticas por par.'];
if isempty(K)
    manifest.phase_negative_runs = NaN;
    manifest.total_runs = NaN;
else
    manifest.phase_negative_runs = 2 * double(K);
    manifest.total_runs = 554 + 2 * double(K);
end
manifest.total = manifest.total_runs;
manifest.main_TA_I = [0.75, 1.25, 2];
manifest.main_TB_I = [0.5, 1, 2];
manifest.main_p_I = [0.5, 1.1, 1.5, 2.2, 3];
manifest.main_phiB_over_TB = [0, 0.5];
manifest.p_perturbation_tick = 10;
manifest.phase_perturbation_tick = 1;
manifest.full_grid_executed = false;
end
