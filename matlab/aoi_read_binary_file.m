function bytes = aoi_read_binary_file(path,identifier)
%AOI_READ_BINARY_FILE Leitura exata sem solicitar dados alem do fim do arquivo.
% fread(...,Inf) pode registrar EOF em ferror no MATLAB. Mede o tamanho
% antes de ler; rejeita erro real, leitura parcial e mudanca de tamanho.
% Destinado aos arquivos locais regulares de configuracao e conferencias.
if nargin < 2, identifier = 'aoi:BinaryRead'; end
if isstring(path) && isscalar(path), path = char(path); end
if ~ischar(path) || ~isrow(path) || isempty(path)
    error(identifier,'O caminho deve ser texto escalar nao vazio.');
end
fid = fopen(path,'rb');
if fid < 0, error(identifier,'Nao foi possivel ler %s.',path); end
try
    if fseek(fid,0,'eof') ~= 0
        error(identifier,'Falha ao determinar o tamanho de %s.',path);
    end
    expected = ftell(fid);
    if ~isfinite(expected) || expected < 0 || expected > flintmax || ...
            expected ~= fix(expected) || fseek(fid,0,'bof') ~= 0
        error(identifier,'Tamanho ou posicionamento invalido em %s.',path);
    end
    bytes = zeros(0,1,'uint8'); count = 0;
    if expected > 0
        [bytes,count] = fread(fid,expected,'*uint8');
    end
    [message,code] = ferror(fid);
    if code ~= 0 || count ~= expected || ftell(fid) ~= expected
        error(identifier,'Leitura incompleta de %s (%g de %g bytes): %s.', ...
            path,count,expected,message);
    end
    if fseek(fid,0,'eof') ~= 0 || ftell(fid) ~= expected
        error(identifier,'O tamanho de %s mudou durante a leitura.',path);
    end
catch err
    fclose(fid);
    rethrow(err);
end
if fclose(fid) ~= 0
    error(identifier,'Falha ao fechar %s apos a leitura.',path);
end
end
