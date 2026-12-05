function outdir = aoi_prepare_output_dir(outdir,label)
%AOI_PREPARE_OUTPUT_DIR Reserva pasta vazia; nunca reutiliza pasta com dados.
% Sem caminho: results/<runtime>_<UTCsegundos>[_NNN].
% Com caminho: aceita somente inexistente ou vazio, inclusive arquivos ocultos.
if nargin < 1, outdir = ''; end
if nargin < 2, label = 'execucao'; end
if isstring(outdir) && isscalar(outdir), outdir = char(outdir); end
if ~ischar(outdir) || (~isempty(outdir) && ~isrow(outdir))
    error('aoi:InvalidOutputDirectory','O caminho de saida deve ser um texto escalar.');
end
if isempty(outdir)
    root = fileparts(fileparts(mfilename('fullpath')));
    parent = fullfile(root,'results');
    if ~exist(parent,'dir')
        [ok,msg] = mkdir(parent);
        if ~ok, error('aoi:CreateDirectory','%s',msg); end
    end
    if exist('OCTAVE_VERSION','builtin')
        runtime_tag = ['Octave_' OCTAVE_VERSION];
    else
        runtime_tag = ['MATLAB_' version('-release')];
    end
    runtime_tag = regexprep(runtime_tag,'[^A-Za-z0-9_.-]','_');
    [~,stamp] = aoi_utc_now();
    stem = [runtime_tag '_' stamp];
    index = 0;
    while true
        candidate = fullfile(parent,stem);
        if index > 0, candidate = fullfile(parent,sprintf('%s_%03d',stem,index)); end
        if ~exist(candidate,'file') && ~exist(candidate,'dir')
            [ok,msg] = mkdir(candidate);
            if ~ok, error('aoi:CreateDirectory','%s',msg); end
            % mkdir em pasta criada simultaneamente por outro processo retorna
            % mensagem de existencia. Nesse caso, procurar o proximo sufixo.
            if isempty(msg), outdir=candidate; return; end
        end
        index = index+1;
    end
end
if exist(outdir,'dir')
    entries = dir(outdir);
    names = {entries.name};
    keep = ~strcmp(names,'.') & ~strcmp(names,'..');
    if any(keep)
        error('aoi:OutputExists', ...
            'Saida de %s ja contem arquivos: %s. Escolha outra pasta.',label,outdir);
    end
elseif exist(outdir,'file')
    error('aoi:OutputExists','O caminho de saida ja existe como arquivo: %s.',outdir);
else
    [ok,msg] = mkdir(outdir);
    if ~ok, error('aoi:CreateDirectory','%s',msg); end
end
end
