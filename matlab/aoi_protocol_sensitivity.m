function rows = aoi_protocol_sensitivity(b,minus,plus,family,threshold,deltaI)
%AOI_PROTOCOL_SENSITIVITY Consolidacao descritiva; nao executa simulacoes.
% Desvio central = M0 - (Mminus+Mplus)/2, conforme especificacao.
% A classificacao usa somente a idade media e o limiar fornecido.
rows = cell(0,18); obs = {'A','P','C'}; entities = {'FIFO','SUB','GAIN'};
metric = {'mean_I','peak_mean_I','supremum_I','E'};
allL = b.cfg.L_tick(:);
if ~isempty(minus), allL = union(allL,minus.cfg.L_tick(:)); end
if ~isempty(plus), allL = union(allL,plus.cfg.L_tick(:)); end
for io = 1:3
    for ie = 1:3
        for im = 1:4
            limits = NaN;
            if strcmp(metric{im},'E'), limits = double(allL); end
            for j = 1:numel(limits)
                L = limits(j);
                v0 = metric_value(b,entities{ie},obs{io},metric{im},L);
                vm = metric_value(minus,entities{ie},obs{io},metric{im},L);
                vp = metric_value(plus,entities{ie},obs{io},metric{im},L);
                dm = vm-v0; dp = vp-v0;
                label = 'not_classified'; flag = NaN; usedthreshold = NaN;
                if strcmp(metric{im},'mean_I')
                    usedthreshold = threshold;
                    flag = (isfinite(dm) && abs(dm)>threshold) || (isfinite(dp) && abs(dp)>threshold);
                    if isfinite(dm) && isfinite(dp)
                        label = aoi_classify_response(dm,dp,threshold);
                    else
                        label = 'one_direction_test_only';
                    end
                end
                central_deviation = v0-(vm+vp)/2;
                rows(end+1,:) = {b.base_id,family,entities{ie},obs{io},metric{im},L, ...
                    vm,v0,vp,dm,dp,central_deviation,deltaI,usedthreshold, ...
                    flag,label,~isempty(minus),~isempty(plus)}; %#ok<AGROW>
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

