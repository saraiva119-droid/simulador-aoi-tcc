function aoi_write_json(path,value)
%AOI_WRITE_JSON Grava JSON UTF-8 novo, sem substituir arquivo existente.
% Confere escrita e fechamento. Protecao de uso serial, sem promessa de lock.
if exist(path,'file') || exist(path,'dir')
    error('aoi:OutputExists','O arquivo de saida ja existe: %s.',path);
end
[safe_value,integer_notes] = json_safe(value,'$');
if ~isempty(integer_notes)
    annotation = struct('schema_version',1, ...
        'integer_policy',['Integers within [-2^53,2^53] are JSON numbers. ' ...
            'Arrays containing a larger integer are decimal strings, preserving exact values.'], ...
        'converted_integer_fields',{integer_notes});
    if isstruct(safe_value) && isscalar(safe_value)
        if isfield(safe_value,'json_serialization')
            error('aoi:JSONMetadataConflict','O campo json_serialization ja existe.');
        end
        safe_value.json_serialization = annotation;
    else
        safe_value = struct('data',{safe_value},'json_serialization',annotation);
    end
end
% Outros tipos invalidos continuam a provocar o erro original de jsonencode.
% NaN/Inf e flags logicas conservam a convencao de jsonencode (null/boolean).
encoded = jsonencode(safe_value);
expected_bytes = numel(unicode2native([encoded char(10)],'UTF-8'));
fid = fopen(path,'w','n','UTF-8');
if fid < 0, error('aoi:Output','Nao foi possivel criar %s.',path); end
try
    written = fprintf(fid,'%s\n',encoded);
    [write_message,write_error] = ferror(fid);
catch err
    fclose(fid);
    rethrow(err);
end
close_status = fclose(fid);
if written ~= expected_bytes || write_error ~= 0 || close_status ~= 0
    error('aoi:OutputWrite', ...
        'Falha ao concluir %s (bytes=%d/%d; escrita=%d; fechamento=%d): %s', ...
        path,written,expected_bytes,write_error,close_status,write_message);
end
end

function [y,notes] = json_safe(x,path)
% Normaliza inteiros antes do jsonencode, que tem limitacoes no Octave.
% A faixa e conferida no tipo inteiro ANTES da conversao para double.
notes = {};
if isstruct(x)
    y = x; names = fieldnames(x);
    for k=1:numel(x)
        for j=1:numel(names)
            child = sprintf('%s(%d).%s',path,k,names{j});
            [y(k).(names{j}),extra] = json_safe(x(k).(names{j}),child);
            notes = [notes extra];
        end
    end
elseif iscell(x)
    y = cell(size(x));
    for k=1:numel(x)
        [y{k},extra] = json_safe(x{k},sprintf('%s{%d}',path,k));
        notes = [notes extra];
    end
elseif isinteger(x)
    if isa(x,'uint64')
        exact = all(x(:) <= uint64(flintmax));
    elseif isa(x,'int64')
        limit = int64(flintmax);
        exact = all(x(:) >= -limit & x(:) <= limit);
    else
        exact = true;
    end
    if exact
        y = double(x);
    else
        format = '%d';
        if isa(x,'uint64'), format = '%u'; end
        y = arrayfun(@(v) sprintf(format,v),x,'UniformOutput',false);
        if isscalar(x), y = y{1}; end
        notes = {struct('path',path,'original_class',class(x), ...
            'original_size',size(x),'encoding','decimal_string')};
    end
else
    y = x;
end
end
