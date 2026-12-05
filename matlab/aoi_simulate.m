function r = aoi_simulate(cfg)
%AOI_SIMULATE Cadeia deterministica de atualizacoes A -> P -> B.
%   Calendario de seis candidatos, na ordem de desempate fimP, fimA, fimB,
%   geracao, oppA, oppB. As chegadas a jusante pertencem ao mesmo evento
%   de termino. A politica altera somente a mensagem na espera de P.
%   Estado: [A_servico A_espera P_servico P_espera B_servico B_espera uC].
%   As seis primeiras posicoes guardam seq; uC e um instante de geracao.
%   O valor -1 representa ausencia. seq comeca em zero, geracao=seq*I.

cfg = aoi_validate_config(cfg);
t1 = cfg.t1_tick;
never = t1 + int64(1); % Candidato fora do horizonte: nunca sera executado.
state = -ones(1,7,'int64');
% Contadores: linhas A/P/B; colunas chegadas/conclusoes/descartes.
counts = zeros(3,3,'int64');
wcounts = zeros(3,3,'int64');
service_start = -ones(1,3,'int64');
service_checks = int64(0);
event_count = int64(0);
next_seq = int64(0);
calendar = repmat(never,1,6);
calendar(4) = int64(0);
calendar(5) = within_horizon(cfg.phiA_tick, t1, never);
calendar(6) = within_horizon(cfg.phiB_tick, t1, never);
event_names = {'fimP','fimA','fimB','geracao','oppA','oppB'};

% Nao pode haver mais conclusoes por etapa que mensagens geradas.
max_deliveries = double(idivide(t1,cfg.I_tick,'floor')) + 1;
A = zeros(max_deliveries,2,'int64');
P = zeros(max_deliveries,2,'int64');
C = zeros(max_deliveries,2,'int64');
nA = 0; nP = 0; nC = 0;
last_seq = -ones(1,3,'int64');

empty_trace = struct('event_id',{},'t_tick',{},'event',{},'seq',{}, ...
    'generated_tick',{},'action',{},'discard_reason',{},'discarded_seq',{}, ...
    'before',{},'after',{},'counters_before',{},'counters_after',{}, ...
    'window_counters_before',{},'window_counters_after',{});
trace = empty_trace;
trace_count = 0;
coincidence_trace = empty_trace;
coincidence_trace_count = 0;
coincidence_log = struct('t_tick',{},'PB',{},'AP',{},'GA',{}, ...
    'GA_full',{},'before',{},'after_group',{},'first_event_id',{},'last_event_id',{});
log_count = 0;
coincidences = struct('PB',int64(0),'AP',int64(0),'GA',int64(0), ...
    'PB_window',int64(0),'AP_window',int64(0),'GA_window',int64(0), ...
    'GA_full',int64(0),'GA_full_window',int64(0));
unused_A = int64(0); unused_B = int64(0);
w_unused_A = int64(0); w_unused_B = int64(0);

while true
    t = min(calendar);
    if t > t1
        break;
    end
    present = (calendar == t);
    in_window = (t > cfg.t0_tick && t <= t1);
    win = int64(in_window);

    % Classificar simultaneidades antes de qualquer transicao deste horario.
    PB = present(1) && present(6);
    AP = present(1) && present(2);
    GA = present(4) && present(5);
    GA_full = GA && state(2) >= 0;
    coincidence_group = PB || AP || GA;
    if coincidence_group
        log_count = log_count + 1;
        coincidence_log(log_count) = struct('t_tick',t,'PB',PB,'AP',AP, ...
            'GA',GA,'GA_full',GA_full,'before',state,'after_group',state, ...
            'first_event_id',event_count,'last_event_id',event_count);
        coincidences.PB = coincidences.PB + int64(PB);
        coincidences.AP = coincidences.AP + int64(AP);
        coincidences.GA = coincidences.GA + int64(GA);
        coincidences.GA_full = coincidences.GA_full + int64(GA_full);
        if in_window
            coincidences.PB_window = coincidences.PB_window + int64(PB);
            coincidences.AP_window = coincidences.AP_window + int64(AP);
            coincidences.GA_window = coincidences.GA_window + int64(GA);
            coincidences.GA_full_window = coincidences.GA_full_window + int64(GA_full);
        end
    end

    for e = 1:6
        if ~present(e)
            continue;
        end
        capture = cfg.record_trace && t <= cfg.trace_until_tick;
        capture_transition = capture || coincidence_group;
        if capture_transition
            before = state;
            counters_before = counts;
            window_counters_before = wcounts;
        end
        msg = int64(-1);
        discarded = int64(-1);
        action = '';
        reason = '';

        switch e
            case 1 % Fim P: observar, admitir em B e iniciar a espera de P.
                msg = state(3);
                check_service(msg, t, service_start(2), cfg.p_tick);
                service_checks = service_checks + int64(1);
                check_order(msg, last_seq(2));
                last_seq(2) = msg;
                nP = nP+1;
                P(nP,:) = [t, msg.*cfg.I_tick];
                counts(2,2) = counts(2,2)+int64(1);
                wcounts(2,2) = wcounts(2,2)+win;
                state(3) = int64(-1);
                calendar(1) = never;
                service_start(2) = int64(-1);

                counts(3,1) = counts(3,1)+int64(1);
                wcounts(3,1) = wcounts(3,1)+win;
                if state(6) < 0
                    state(6) = msg;
                    action = 'conclusao_P_admissao_B';
                else
                    counts(3,3) = counts(3,3)+int64(1);
                    wcounts(3,3) = wcounts(3,3)+win;
                    discarded = msg;
                    reason = 'espera_B_cheia';
                    action = 'conclusao_P_descarte_B';
                end
                if state(4) >= 0
                    state(3) = state(4);
                    state(4) = int64(-1);
                    service_start(2) = t;
                    calendar(1) = after_duration(t,cfg.p_tick,t1,never);
                    action = [action '_inicio_espera_P'];
                end

            case 2 % Fim A: observar e aplicar a admissao/politica de P.
                msg = state(1);
                check_service(msg,t,service_start(1),cfg.tauA_tick);
                service_checks = service_checks+int64(1);
                check_order(msg,last_seq(1));
                last_seq(1) = msg;
                nA = nA+1;
                A(nA,:) = [t,msg.*cfg.I_tick];
                counts(1,2) = counts(1,2)+int64(1);
                wcounts(1,2) = wcounts(1,2)+win;
                state(1) = int64(-1);
                calendar(2) = never;
                service_start(1) = int64(-1);
                counts(2,1) = counts(2,1)+int64(1);
                wcounts(2,1) = wcounts(2,1)+win;
                if state(3) < 0
                    state(3) = msg;
                    service_start(2) = t;
                    calendar(1) = after_duration(t,cfg.p_tick,t1,never);
                    action = 'conclusao_A_inicio_P';
                elseif state(4) < 0
                    state(4) = msg;
                    action = 'conclusao_A_espera_P';
                else
                    counts(2,3) = counts(2,3)+int64(1);
                    wcounts(2,3) = wcounts(2,3)+win;
                    if strcmp(cfg.policy,'SUB') && msg > state(4)
                        discarded = state(4);
                        state(4) = msg;
                        reason = 'substituicao_na_espera_P';
                        action = 'conclusao_A_substituicao_P';
                    else
                        discarded = msg;
                        if strcmp(cfg.policy,'FIFO')
                            reason = 'espera_P_cheia_FIFO';
                        else
                            reason = 'chegada_nao_mais_recente_P';
                        end
                        action = 'conclusao_A_descarte_P';
                    end
                end

            case 3 % Fim B: entregar ao consumidor.
                msg = state(5);
                check_service(msg,t,service_start(3),cfg.tauB_tick);
                service_checks = service_checks+int64(1);
                check_order(msg,last_seq(3));
                last_seq(3) = msg;
                nC = nC+1;
                C(nC,:) = [t,msg.*cfg.I_tick];
                counts(3,2) = counts(3,2)+int64(1);
                wcounts(3,2) = wcounts(3,2)+win;
                state(5) = int64(-1);
                calendar(3) = never;
                service_start(3) = int64(-1);
                state(7) = max(state(7),msg.*cfg.I_tick);
                action = 'conclusao_B_entrega_consumidor';

            case 4 % Geracao passa sempre pela espera de A.
                msg = next_seq;
                next_seq = next_seq+int64(1);
                counts(1,1) = counts(1,1)+int64(1);
                wcounts(1,1) = wcounts(1,1)+win;
                if state(2) < 0
                    state(2) = msg;
                    action = 'geracao_admissao_A';
                else
                    counts(1,3) = counts(1,3)+int64(1);
                    wcounts(1,3) = wcounts(1,3)+win;
                    discarded = msg;
                    reason = 'espera_A_cheia';
                    action = 'geracao_descarte_A';
                end
                calendar(4) = after_duration(t,cfg.I_tick,t1,never);

            case 5 % Oportunidade A: nao se acumula quando inutilizada.
                if state(1) < 0 && state(2) >= 0
                    msg = state(2);
                    state(1) = msg;
                    state(2) = int64(-1);
                    service_start(1) = t;
                    calendar(2) = after_duration(t,cfg.tauA_tick,t1,never);
                    action = 'inicio_A';
                else
                    unused_A = unused_A+int64(1);
                    w_unused_A = w_unused_A+win;
                    action = 'oportunidade_A_inutilizada';
                end
                calendar(5) = after_duration(t,cfg.TA_tick,t1,never);

            case 6 % Oportunidade B ocorre depois de fimP/fimB no empate.
                if state(5) < 0 && state(6) >= 0
                    msg = state(6);
                    state(5) = msg;
                    state(6) = int64(-1);
                    service_start(3) = t;
                    calendar(3) = after_duration(t,cfg.tauB_tick,t1,never);
                    action = 'inicio_B';
                else
                    unused_B = unused_B+int64(1);
                    w_unused_B = w_unused_B+win;
                    action = 'oportunidade_B_inutilizada';
                end
                calendar(6) = after_duration(t,cfg.TB_tick,t1,never);
        end

        % Conferencias exatas apos cada evento, incluindo admissoes a jusante.
        check_state(state,counts,service_start);
        if capture_transition
            generated = int64(-1);
            if msg >= 0
                generated = msg.*cfg.I_tick;
            end
            transition = struct('event_id',event_count,'t_tick',t, ...
                'event',event_names{e},'seq',msg,'generated_tick',generated, ...
                'action',action,'discard_reason',reason,'discarded_seq',discarded, ...
                'before',before,'after',state,'counters_before',counters_before, ...
                'counters_after',counts,'window_counters_before',window_counters_before, ...
                'window_counters_after',wcounts);
            if capture
                trace_count = trace_count+1;
                trace(trace_count) = transition;
            end
            if coincidence_group
                coincidence_trace_count = coincidence_trace_count+1;
                coincidence_trace(coincidence_trace_count) = transition;
            end
        end
        event_count = event_count+int64(1);
    end
    if coincidence_group
        coincidence_log(log_count).after_group = state;
        coincidence_log(log_count).last_event_id = event_count-int64(1);
    end
end

A = A(1:nA,:); P = P(1:nP,:); C = C(1:nC,:);
r.cfg = cfg;
r.deliveries = struct('A',A,'P',P,'C',C);
r.metrics = struct('A',aoi_metrics(A,cfg),'P',aoi_metrics(P,cfg), ...
    'C',aoi_metrics(C,cfg));
r.trace = trace;
r.coincidence_trace = coincidence_trace;
% O intervalo de L e apenas sinalizado: o motor nao altera a configuracao.
r.L_range_exceeded = r.metrics.A.L_range_exceeded || ...
    r.metrics.P.L_range_exceeded || r.metrics.C.L_range_exceeded;
r.counters = struct('A',counter_struct(counts,wcounts,1), ...
    'P',counter_struct(counts,wcounts,2),'B',counter_struct(counts,wcounts,3));
r.counters.A.unused_opportunities = unused_A;
r.counters.A.window_unused_opportunities = w_unused_A;
r.counters.B.unused_opportunities = unused_B;
r.counters.B.window_unused_opportunities = w_unused_B;
r.final_state = state;
r.coincidences = coincidences;
r.coincidence_log = coincidence_log;
r.gaps = calculate_gaps(P,A,cfg);
r.diagnostics = struct('event_count',event_count, ...
    'balance_checks',int64(3).*event_count,'uniqueness_checks',event_count, ...
    'capacity_checks',event_count,'service_checks',service_checks, ...
    'delivery_order_checks',service_checks,'trace_records',int64(trace_count), ...
    'coincidence_trace_records',int64(coincidence_trace_count));
end

function t = within_horizon(t,t1,never)
if t > t1
    t = never;
end
end

function next = after_duration(t,duration,t1,never)
% Testar a diferenca antes da soma protege contra overflow de parametros.
if duration <= t1-t
    next = t+duration;
else
    next = never;
end
end

function check_service(msg,t,start,duration)
if msg < 0 || start < 0 || t-start ~= duration
    error('aoi:ServiceInvariant', 'Termino sem servico ou duracao divergente.');
end
end

function check_order(seq,previous)
if seq <= previous
    error('aoi:DeliveryOrder', 'A geracao entregue deve ser estritamente crescente.');
end
end

function check_state(state,counts,service_start)
active = state(1:6);
active = active(active >= 0);
if numel(unique(active)) ~= numel(active)
    error('aoi:UniquenessInvariant', 'Uma mensagem ocupa mais de uma posicao.');
end
occupied = int64([sum(state(1:2)>=0);sum(state(3:4)>=0);sum(state(5:6)>=0)]);
if any(counts(:,1) ~= counts(:,2)+counts(:,3)+occupied)
    error('aoi:BalanceInvariant', 'Falha no balanco de mensagens da etapa.');
end
if state(3) < 0 && state(4) >= 0
    error('aoi:ProcessorInvariant', 'P nao pode permanecer livre com espera ocupada.');
end
if any((state([1 3 5]) >= 0) ~= (service_start >= 0))
    error('aoi:ServiceInvariant', 'Estado de servico inconsistente com seu inicio.');
end
end

function c = counter_struct(total,window,k)
c = struct('arrivals',total(k,1),'completed',total(k,2),'dropped',total(k,3), ...
    'window_arrivals',window(k,1),'window_completed',window(k,2), ...
    'window_dropped',window(k,3));
end

function gaps = calculate_gaps(P,A,cfg)
gaps = struct('PB_previous_min_tick',NaN,'PB_next_min_tick',NaN,'AP_min_tick',NaN);
ptimes = P(P(:,1)>cfg.t0_tick & P(:,1)<=cfg.t1_tick,1);
if isempty(ptimes)
    return;
end
prev_min = intmax('int64');
next_min = intmax('int64');
for k = 1:numel(ptimes)
    t = ptimes(k);
    if t >= cfg.phiB_tick
        rem = mod(t-cfg.phiB_tick,cfg.TB_tick);
        prev_min = min(prev_min,rem);
        if rem == 0
            next_min = int64(0);
        else
            next_min = min(next_min,cfg.TB_tick-rem);
        end
    else
        next_min = min(next_min,cfg.phiB_tick-t);
    end
end
if prev_min ~= intmax('int64')
    gaps.PB_previous_min_tick = prev_min;
end
if next_min ~= intmax('int64')
    gaps.PB_next_min_tick = next_min;
end
if isempty(A)
    return;
end
atimes = A(:,1);
j = 1;
nearest = intmax('int64');
for k = 1:numel(ptimes)
    while j < numel(atimes) && atimes(j+1) <= ptimes(k)
        j = j+1;
    end
    nearest = min(nearest,abs(ptimes(k)-atimes(j)));
    if j < numel(atimes)
        nearest = min(nearest,abs(ptimes(k)-atimes(j+1)));
    end
end
gaps.AP_min_tick = nearest;
end
