function execution = aoi_provenance()
%AOI_PROVENANCE Captura ambiente e hashes antes de uma execucao.
% Escopo dinamico: *.m na raiz, matlab/*.m e o JSON de referencia.
% Agregado: SHA-256 dos bytes ASCII da concatenacao, em ordem de caminho:
%   caminho relativo com / + LF + SHA256 minusculo do arquivo + LF.
% O hash identifica estes arquivos, nao os documentos nem bibliotecas externas.
root = fileparts(fileparts(mfilename('fullpath')));
fixture_rel = 'data/Dados_Verificacao_Semana2.json';
fixture_path = fullfile(root,'data','Dados_Verificacao_Semana2.json');
J = jsondecode(fileread(fixture_path));
if ~isfield(J,'metadata') || ~isfield(J.metadata,'versao')
    error('aoi:FixtureVersion','A versao do JSON de referencia esta ausente.');
end
paths = {fixture_rel};
roots = {root,fullfile(root,'matlab')};
prefixes = {'','matlab/'};
for q=1:numel(roots)
    listing = dir(fullfile(roots{q},'*.m'));
    for k=1:numel(listing)
        if ~listing(k).isdir
            paths{end+1} = [prefixes{q} listing(k).name];
        end
    end
end
paths = sort(paths);
% O hash so representa o codigo executavel se o resolvedor de funcoes aponta
% para os mesmos arquivos. A pasta corrente pode sombrear entradas do path.
for k=1:numel(paths)
    if strncmp(paths{k},'matlab/',7)
        [~,function_name] = fileparts(paths{k});
        resolved = which(function_name);
        expected = fullfile(root,strrep(paths{k},'/',filesep));
        if isempty(resolved) || ~strcmp(canonical_source_path(resolved), ...
                                      canonical_source_path(expected))
            error('aoi:SourceShadowed', ...
                ['A funcao %s resolve para "%s", mas o pacote espera "%s". ' ...
                 'Remova o conflito de pasta/path antes de executar.'], ...
                function_name,resolved,expected);
        end
    end
end
files = repmat(struct('path','','sha256',''),numel(paths),1);
manifest = '';
fixture_sha256 = '';
for k=1:numel(paths)
    f = fullfile(root,strrep(paths{k},'/',filesep));
    bytes = aoi_read_binary_file(f,'aoi:SourceRead');
    h = aoi_sha256_bytes(bytes);
    files(k) = struct('path',paths{k},'sha256',h);
    manifest = [manifest paths{k} char(10) h char(10)];
    if strcmp(paths{k},fixture_rel), fixture_sha256 = h; end
end
if exist('OCTAVE_VERSION','builtin')
    runtime = ['GNU Octave ' OCTAVE_VERSION];
else
    runtime = ['MATLAB ' version];
end
[executed_at,~] = aoi_utc_now();
v = aoi_version();
execution = struct('schema_version',1,'runtime',runtime, ...
    'executed_at',executed_at,'timezone','UTC', ...
    'code_version',v.code_version,'spec_version',v.spec_version, ...
    'fixture_version',J.metadata.versao,'fixture_sha256',fixture_sha256, ...
    'source_sha256',aoi_sha256_bytes(uint8(manifest)), ...
    'source_hash_scheme','sha256(relative_path + LF + file_sha256 + LF), sorted paths', ...
    'capture_stage','before_execution','resolved_source_check',true, ...
    'file_count',numel(files),'files',files);
end

function path = canonical_source_path(path)
% Resolve caminhos absolutos, .. e links antes de comparar o arquivo real.
if exist('OCTAVE_VERSION','builtin')
    canonical = canonicalize_file_name(path);
    if ~isempty(canonical), path = canonical; end
else
    entry = javaObject('java.io.File',path);
    path = char(entry.getCanonicalPath());
end
path = strrep(path,'\','/');
if ispc, path = lower(path); end
end
