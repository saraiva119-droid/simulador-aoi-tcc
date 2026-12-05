function label = aoi_classify_response(dm, dp, threshold)
%AOI_CLASSIFY_RESPONSE Descreve as duas diferenças, sem atribuição causal.
% dm=Mminus-M0 e dp=Mplus-M0, expressos em unidades de I. A comparação
% com o limiar é estrita: valores exatamente iguais ao limiar não o excedem.
if nargin < 3
    threshold = 0.05;
end
if ~isnumeric(dm) || ~isreal(dm) || ~isscalar(dm) || ~isfinite(dm) || ...
        ~isnumeric(dp) || ~isreal(dp) || ~isscalar(dp) || ~isfinite(dp)
    error('aoi:InvalidResponse', 'dm e dp devem ser escalares numéricos reais e finitos.');
end
if ~isnumeric(threshold) || ~isreal(threshold) || ~isscalar(threshold) || ...
        ~isfinite(threshold) || threshold < 0
    error('aoi:InvalidThreshold', 'threshold deve ser um escalar finito não negativo.');
end
minus_above = abs(dm) > threshold;
plus_above = abs(dp) > threshold;
if ~minus_above && ~plus_above
    label = 'abaixo_limiar';
elseif xor(minus_above, plus_above)
    label = 'unilateral';
elseif sign(dm) == sign(dp)
    label = 'bilateral_mesmo_sinal';
else
    label = 'bilateral_sinais_opostos';
end
end
