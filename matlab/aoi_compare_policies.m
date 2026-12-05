function comparison = aoi_compare_policies(rF, rS)
%AOI_COMPARE_POLICIES Confere invariantes do par e diferenças das métricas.
% Ganhos usam FIFO menos SUB. NaN indica métrica não avaliável. O campo
% passed cobre as conferências aplicáveis; all_metrics_evaluable informa
% se todas as métricas de média/pico/supremo/E puderam ser comparadas.
required_cfg = {'I_tick','TA_tick','TB_tick','p_tick','tauA_tick','tauB_tick', ...
    'phiA_tick','phiB_tick','t0_tick','t1_tick','L_tick'};
if ~isstruct(rF) || ~isstruct(rS) || ~isfield(rF, 'cfg') || ~isfield(rS, 'cfg')
    error('aoi:InvalidPair', 'As entradas devem ser dois resultados de aoi_simulate.');
end
if ~strcmp(rF.cfg.policy, 'FIFO') || ~strcmp(rS.cfg.policy, 'SUB')
    error('aoi:InvalidPair', 'Informe FIFO primeiro e SUB depois.');
end
for k = 1:numel(required_cfg)
    f = required_cfg{k};
    if ~isfield(rF.cfg,f) || ~isfield(rS.cfg,f)
        error('aoi:DifferentConfiguration', 'As execuções do par diferem em %s.', f);
    end
    cfgF = rF.cfg.(f);
    cfgS = rS.cfg.(f);
    if ~isequal(cfgF(:), cfgS(:))
        error('aoi:DifferentConfiguration', 'As execuções do par diferem em %s.', f);
    end
end
comparison = struct();
comparison.tolerance_I = 1e-9;
comparison.tolerance_fraction = 1e-9;
comparison.gain_definition = 'FIFO menos SUB';
comparison.passed = true;
comparison.all_metrics_evaluable = true;
observations = {'A','P','C'};
metric_names = {'mean_I','peak_mean_I','supremum_I','E'};
for k = 1:numel(observations)
    obs = observations{k};
    dF = rF.deliveries.(obs);
    dS = rS.deliveries.(obs);
    if size(dF,2) ~= 2 || size(dS,2) ~= 2
        error('aoi:InvalidDeliveries', 'As entregas devem ser matrizes N por 2.');
    end
    equal_times = isequal(dF(:,1), dS(:,1));
    same_length = size(dF,1) == size(dS,1);
    dominance = same_length && all(dS(:,2) >= dF(:,2));
    strictF = isempty(dF) || all(diff(dF(:,2)) > 0);
    strictS = isempty(dS) || all(diff(dS(:,2)) > 0);
    comparison.equal_delivery_times.(obs) = equal_times;
    comparison.timestamp_dominance.(obs) = dominance;
    comparison.strict_generations_FIFO.(obs) = strictF;
    comparison.strict_generations_SUB.(obs) = strictS;
    comparison.passed = comparison.passed && equal_times && dominance && strictF && strictS;
    point = struct();
    for j = 1:numel(metric_names)
        name = metric_names{j};
        f = rF.metrics.(obs).(name);
        s = rS.metrics.(obs).(name);
        if numel(f) ~= numel(s)
            error('aoi:DifferentMetrics', 'Os tamanhos das métricas diferem em %s.%s.', obs, name);
        end
        s = reshape(s, size(f));
        finite = isfinite(f) & isfinite(s);
        gain = f - s;
        inequality = NaN(size(gain));
        tolerance = comparison.tolerance_I;
        if strcmp(name,'E')
            tolerance = comparison.tolerance_fraction;
        end
        inequality(finite) = gain(finite) >= -tolerance;
        % Valor finito contra NaN representa falha de comparabilidade.
        matching_definition = isequal(isfinite(f), isfinite(s));
        point.(name) = inequality;
        comparison.gains.(obs).(name) = gain;
        comparison.passed = comparison.passed && matching_definition && ...
            all(inequality(finite) == 1);
        comparison.all_metrics_evaluable = comparison.all_metrics_evaluable && all(finite(:));
    end
    comparison.metric_inequalities.(obs) = point;
    comparison.equal_renewal_count.(obs) = ...
        rF.metrics.(obs).renewals == rS.metrics.(obs).renewals;
    comparison.equal_peak_count.(obs) = ...
        rF.metrics.(obs).peak_count == rS.metrics.(obs).peak_count;
    comparison.passed = comparison.passed && comparison.equal_renewal_count.(obs) && ...
        comparison.equal_peak_count.(obs);
end
comparison.interpretation = ['As conferências se aplicam a este par de execuções determinísticas. ' ...
    'Elas não demonstram otimalidade fora do modelo declarado. ' ...
    'Conferências NaN não fornecem evidência da desigualdade entre métricas.'];
if ~comparison.passed
    error('aoi:PolicyComparisonFailed', ...
        'O par viola invariantes de entregas, timestamps, renovações ou métricas.');
end
end
