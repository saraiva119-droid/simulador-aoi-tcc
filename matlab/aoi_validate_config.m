function cfg = aoi_validate_config(cfg)
%AOI_VALIDATE_CONFIG Valida entradas e converte tempos sem arredondamento.
%   O horizonte e limitado a 10^9 ticks para proteger a aritmetica int64
%   das integrais. Duracoes maiores que o horizonte sao permitidas; seus
%   terminos nao sao executados. Um double acima de flintmax e rejeitado.

if ~isstruct(cfg) || ~isscalar(cfg)
    error('aoi:InvalidConfig', 'A configuracao deve ser uma struct escalar.');
end
scalars = {'I_tick','TA_tick','TB_tick','p_tick','tauA_tick','tauB_tick', ...
    'phiA_tick','phiB_tick','t0_tick','t1_tick','trace_until_tick'};
required = [scalars, {'L_tick','policy','record_trace'}];
for k = 1:numel(required)
    if ~isfield(cfg, required{k})
        error('aoi:MissingField', 'Campo obrigatorio ausente: %s.', required{k});
    end
end
for k = 1:numel(scalars)
    f = scalars{k};
    cfg.(f) = checked_integer(cfg.(f), f, true);
end
cfg.L_tick = checked_integer(cfg.L_tick, 'L_tick', false);
if ~isvector(cfg.L_tick) || isempty(cfg.L_tick)
    error('aoi:InvalidThresholds', 'L_tick deve ser um vetor nao vazio.');
end
cfg.L_tick = reshape(cfg.L_tick, 1, []);
if any(diff(cfg.L_tick) < 0)
    error('aoi:InvalidThresholds', 'L_tick deve estar em ordem nao decrescente.');
end
if cfg.I_tick ~= 1000
    error('aoi:InvalidTimeUnit', 'I_tick deve ser 1000 neste protocolo.');
end
positive = {'TA_tick','TB_tick','p_tick','tauA_tick','tauB_tick'};
for k = 1:numel(positive)
    if cfg.(positive{k}) <= 0
        error('aoi:InvalidDuration', '%s deve ser positivo.', positive{k});
    end
end
if cfg.t1_tick > 1000000000 || cfg.t1_tick <= cfg.t0_tick
    error('aoi:InvalidWindow', 'Exige-se 0 <= t0_tick < t1_tick <= 10^9.');
end
if cfg.tauA_tick >= cfg.TA_tick || cfg.tauB_tick >= cfg.TB_tick
    error('aoi:InvalidLink', 'Cada transmissao deve ser menor que o periodo do enlace.');
end
if cfg.phiA_tick >= cfg.TA_tick || cfg.phiB_tick >= cfg.TB_tick
    error('aoi:InvalidPhase', 'Cada fase deve pertencer a [0, periodo).');
end
if cfg.trace_until_tick > cfg.t1_tick
    error('aoi:InvalidTraceWindow', 'trace_until_tick nao pode ultrapassar t1_tick.');
end
if isstring(cfg.policy) && isscalar(cfg.policy)
    cfg.policy = char(cfg.policy);
end
if ~ischar(cfg.policy) || ~isrow(cfg.policy) || ...
        ~any(strcmp(cfg.policy, {'FIFO','SUB'}))
    error('aoi:InvalidPolicy', 'policy deve ser FIFO ou SUB.');
end
if ~(islogical(cfg.record_trace) && isscalar(cfg.record_trace))
    error('aoi:InvalidTraceFlag', 'record_trace deve ser um logical escalar.');
end
end

function y = checked_integer(x, name, scalar_required)
if ~isnumeric(x) || ~isreal(x) || isempty(x) || issparse(x) || ...
        (scalar_required && ~isscalar(x))
    error('aoi:InvalidInteger', '%s deve conter inteiros numericos reais.', name);
end
if any(~isfinite(x(:))) || any(x(:) < 0)
    error('aoi:InvalidInteger', '%s deve conter inteiros finitos nao negativos.', name);
end
if isa(x, 'uint64')
    if any(x(:) > uint64(intmax('int64')))
        error('aoi:IntegerOverflow', '%s nao cabe em int64.', name);
    end
elseif isfloat(x)
    if any(x(:) ~= fix(x(:))) || any(x(:) > flintmax(class(x)))
        error('aoi:InvalidInteger', ...
            '%s deve conter inteiros exatos; nenhum arredondamento sera aplicado.', name);
    end
end
y = int64(x);
end
