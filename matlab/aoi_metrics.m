function m = aoi_metrics(deliveries, cfg)
%AOI_METRICS Integra a idade continua a partir das entregas [tempo, geracao].
%   Horarios e numeradores sao int64. A rotina aceita geracoes atrasadas:
%   somente uma geracao estritamente maior renova a informacao. As entregas
%   devem estar ordenadas por tempo e pertencer a [0,t1].
%   Uma entrega em t0 define o estado, mas nao conta pico; em t1 pode contar
%   pico sem adicionar area posterior. Sem informacao em t0, mean_I e E sao
%   NaN, embora os acumuladores do trecho definido continuem disponiveis.

cfg = aoi_validate_config(cfg);
deliveries = validate_deliveries(deliveries, cfg.t1_tick);
t0 = cfg.t0_tick;
t1 = cfg.t1_tick;
unit = cfg.I_tick;
W = t1 - t0;
L = cfg.L_tick;
area2 = int64(0);
exceed = zeros(size(L), 'int64');
defined = int64(0);
peak_sum = int64(0);
peak_count = int64(0);
renewals = int64(0);
u = int64(-1);
last = t0;
valid = false;
supremum = int64(-1);

% Receber tudo ate t0 inclusive, sem acrescentar picos ou area.
n = size(deliveries, 1);
k = 1;
while k <= n && deliveries(k,1) <= t0
    if deliveries(k,2) > u
        u = deliveries(k,2);
    end
    k = k + 1;
end
if u >= 0
    valid = true;
    supremum = t0 - u;
end

while k <= n
    t = deliveries(k,1);
    g = deliveries(k,2);
    if u >= 0
        [area2, exceed, defined, supremum] = add_segment( ...
            area2, exceed, defined, supremum, last, t, u, L);
    end
    if g > u
        renewals = renewals + int64(1);
        if u >= 0
            peak_sum = peak_sum + (t - u);
            peak_count = peak_count + int64(1);
        end
        u = g;
        supremum = max(supremum, t-u);
    end
    last = t;
    k = k + 1;
end
if u >= 0
    [area2, exceed, defined, supremum] = add_segment( ...
        area2, exceed, defined, supremum, last, t1, u, L);
end

m.mean_I = NaN;
m.peak_mean_I = NaN;
m.E = NaN(size(L));
m.supremum_I = NaN;
m.age_final_I = NaN;
if valid
    m.mean_I = double(area2) / (2 * double(W) * double(unit));
    m.E = double(exceed) / double(W);
end
if peak_count > 0
    m.peak_mean_I = double(peak_sum) / (double(peak_count) * double(unit));
end
if supremum >= 0
    m.supremum_I = double(supremum) / double(unit);
end
if u >= 0
    m.age_final_I = double(t1-u) / double(unit);
end
m.renewals = renewals;
m.last_generated_tick = u;
m.area2_tick2 = area2;
m.exceed_ticks = exceed;
m.peak_sum_tick = peak_sum;
m.peak_count = peak_count;
m.window_ticks = W;
m.defined_ticks = defined;
m.valid_window = valid;
m.supremum_tick = NaN;
if supremum >= 0
    m.supremum_tick = supremum;
end
% Sem janela integralmente definida, nao se declara cobertura de L.
m.L_range_exceeded = valid && supremum > max(L);
end

function [area2, exceed, defined, supremum] = add_segment( ...
        area2, exceed, defined, supremum, left, right, u, L)
h = right-left;
a = left-u;
% Duas vezes a area elimina a divisao por 2 dentro da aritmetica inteira.
area2 = area2 + int64(2).*a.*h + h.*h;
exceed = exceed + max(int64(0), min(h, a+h-L));
defined = defined+h;
supremum = max(supremum, a+h);
end

function x = validate_deliveries(x, t1)
if ~isnumeric(x) || ~isreal(x) || issparse(x) || ...
        ndims(x) ~= 2 || size(x,2) ~= 2
    error('aoi:InvalidDeliveries', 'As entregas devem ser uma matriz numerica N por 2.');
end
if isempty(x)
    x = zeros(0,2,'int64');
    return;
end
if any(~isfinite(x(:))) || any(x(:) < 0)
    error('aoi:InvalidDeliveries', 'Horarios de entrega e geracao devem ser nao negativos.');
end
if any(x(:) > t1) || (isfloat(x) && any(x(:) ~= fix(x(:))))
    error('aoi:InvalidDeliveries', 'As entregas exigem ticks inteiros no horizonte.');
end
x = int64(x);
if any(diff(x(:,1)) < 0) || any(x(:,2) > x(:,1))
    error('aoi:InvalidDeliveries', 'Exige-se ordem temporal e geracao <= entrega.');
end
end
