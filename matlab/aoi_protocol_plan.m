function plan = aoi_protocol_plan()
%AOI_PROTOCOL_PLAN Plano declarativo; nao executa simulacoes nem cria arquivos.
% Cada item representa um par FIFO/SUB. K e apurado somente na execucao
% original, pela existencia de ao menos uma coincidencia PB em qualquer
% politica, em todo o horizonte. A fase perturbada usa modulo TB.
basecfg = aoi_default_config();
basecfg.t0_tick = int64(1000000);
basecfg.t1_tick = int64(11000000);
basecfg.record_trace = false;
basecfg.trace_until_tick = int64(0);
TA = int64([750 1250 2000]);
TB = int64([500 1000 2000]);
P = int64([500 1100 1500 2200 3000]);
base = repmat(item('', '', '', basecfg, 0), 90, 1);
n = 0;
for ia = 1:numel(TA)
    for ib = 1:numel(TB)
        for ip = 1:numel(P)
            for iph = 0:1
                n = n+1;
                c = basecfg;
                c.TA_tick = TA(ia); c.TB_tick = TB(ib); c.p_tick = P(ip);
                c.phiB_tick = int64(iph)*idivide(TB(ib),int64(2));
                id = sprintf('C%03d',n);
                base(n) = item(id, id, 'baseline', c, 0);
            end
        end
    end
end
fixed = base;
for j = 1:numel(base)
    for direction = [-1 1]
        c = base(j).cfg;
        c.p_tick = c.p_tick + int64(10*direction);
        suffix = 'pminus'; if direction > 0, suffix = 'pplus'; end
        fixed(end+1,1) = item([base(j).base_id '_' suffix], ...
            base(j).base_id, suffix, c, direction); %#ok<AGROW>
    end
end
horizon_triples = int64([750 500 500; 1250 1000 2200; 750 2000 1100]);
for j = 1:size(horizon_triples,1)
    for iph = 0:1
        c = basecfg;
        c.TA_tick = horizon_triples(j,1); c.TB_tick = horizon_triples(j,2);
        c.p_tick = horizon_triples(j,3);
        c.phiB_tick = int64(iph)*idivide(c.TB_tick,int64(2));
        b = find_base(base,c);
        c.t1_tick = int64(21000000);
        fixed(end+1,1) = item([b '_horizon'],b,'horizon',c,0); %#ok<AGROW>
    end
end
c = basecfg; % Caso designado C1: TA=1.25, TB=1, p=2.2, phiB=.5 I.
c.TA_tick = int64(1250); c.TB_tick = int64(1000);
c.p_tick = int64(2200); c.phiB_tick = int64(500);
b = find_base(base,c);
c.phiB_tick = mod(c.phiB_tick+int64(1),c.TB_tick);
fixed(end+1,1) = item([b '_phaseplus'],b,'phaseplus',c,1);
plan = struct();
plan.status = 'planned_not_executed';
plan.code_version = basecfg.code_version;
plan.spec_version = basecfg.spec_version;
plan.manifest = aoi_protocol_manifest();
plan.base_pairs = base;
plan.fixed_pairs = fixed;
plan.designated_phase_base_id = b;
plan.conditional_rule = ['For each original configuration with PB_total > 0 in FIFO OR SUB, ' ...
    'append exactly one pair at mod(phiB_tick-1,TB_tick).'];
plan.fixed_pair_count = numel(fixed);
plan.fixed_run_count = 2*numel(fixed);
plan.conditional_pair_count = NaN;
plan.total_runs = NaN;
plan.total_formula = '554 + 2*K';
plan.full_grid_executed = false;
plan.horizon_triples_tick = horizon_triples;
plan.sensitivity_p_delta_tick = int64(10);
plan.sensitivity_phase_delta_tick = int64(1);
plan.threshold_mean_p_I = 0.05;
plan.threshold_mean_phase_I = 0.01;
plan.threshold_horizon_I_or_fraction = 0.001;
end

function s = item(pairid,baseid,family,cfg,direction)
s = struct('pair_id',pairid,'base_id',baseid,'family',family, ...
    'direction',direction,'cfg',cfg);
end

function id = find_base(base,c)
id = '';
for k = 1:numel(base)
    b = base(k).cfg;
    if b.TA_tick==c.TA_tick && b.TB_tick==c.TB_tick && ...
            b.p_tick==c.p_tick && b.phiB_tick==c.phiB_tick
        id = base(k).base_id;
        break;
    end
end
if isempty(id), error('aoi:MissingBaseline','Configuracao sem correspondente original.'); end
end
