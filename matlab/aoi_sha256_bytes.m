function hex = aoi_sha256_bytes(bytes)
%AOI_SHA256_BYTES SHA-256 dos bytes exatos, sem conversao de fim de linha.
% Octave usa hash; MATLAB usa java.security.MessageDigest, sem toolboxes.
if ~isa(bytes,'uint8')
    error('aoi:HashInput','A entrada do SHA-256 deve ser uint8.');
end
bytes = bytes(:);
if exist('OCTAVE_VERSION','builtin')
    hex = lower(hash('sha256',char(bytes')));
else
    try
        digest = javaMethod('getInstance','java.security.MessageDigest','SHA-256');
        digest.update(typecast(bytes,'int8'));
        raw = typecast(digest.digest(),'uint8');
        hex = lower(reshape(dec2hex(raw,2).',1,[]));
    catch err
        error('aoi:SHA256Unavailable','SHA-256 requer o Java do MATLAB: %s',err.message);
    end
end
end
