function report = run_week4_pilot(preflight_dir,outdir,machine_info)
%RUN_WEEK4_PILOT Executa somente os 20 casos aprovados, apos preflight MATLAB.
% run_week4_pilot('C:\TCC_AoI\piloto\results\MATLAB_...')
% Opcional: outdir (novo/vazio) e machine_info struct com cpu,ram_gb,
% disk_type,onedrive_status. Dados nao informados ficam explicitos.
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root,'matlab'));
if nargin<1 || isempty(preflight_dir)
    error('aoi:PreflightRequired','Informe a pasta criada por run_week4_preflight no MATLAB.');
end
if nargin<2,outdir='';end
if nargin<3,machine_info=struct();end
if ~isstruct(machine_info) || ~isscalar(machine_info)
    error('aoi:MachineInfo','machine_info deve ser uma estrutura escalar.');
end
statusfile=fullfile(preflight_dir,'preflight_status.json');
if ~exist(statusfile,'file'),error('aoi:PreflightRequired','preflight_status.json ausente.');end
q=jsondecode(fileread(statusfile));
meta=aoi_provenance();
if exist('OCTAVE_VERSION','builtin') || ~isfield(q,'status') || ~strcmp(q.status,'passed') || ...
        ~isfield(q,'native_matlab') || ~q.native_matlab || ...
        ~isfield(q,'sources_unchanged') || ~q.sources_unchanged || ...
        ~isfield(q,'execution') || ~strcmp(q.execution.source_sha256,meta.source_sha256) || ...
        ~strcmp(q.execution.code_version,meta.code_version)
    error('aoi:PreflightRequired','Exige preflight aprovado no MATLAB, com este codigo.');
end
expected={'protocol_checks','pilot_checks','selftest','integration'};
if ~isfield(q,'completed_stages') || ~all(ismember(expected,q.completed_stages))
    error('aoi:PreflightRequired','Faltam etapas obrigatorias do preflight.');
end
paths={'protocolo_piloto/configuracoes_piloto.csv','protocolo_piloto/plano_piloto.json'};
if ~isfield(q,'pilot_inputs') || numel(q.pilot_inputs)~=2
    error('aoi:PreflightRequired','Faltam hashes das configuracoes do piloto.');
end
for k=1:2
    id=find(strcmp({q.pilot_inputs.path},paths{k}));
    if numel(id)~=1,error('aoi:PreflightRequired','Configuracao nao identificada.');end
    b=aoi_read_binary_file(fullfile(root,strrep(paths{k},'/',filesep)),'aoi:PilotInputRead');
    if ~strcmp(aoi_sha256_bytes(b),q.pilot_inputs(id).sha256)
        error('aoi:PreflightRequired','Configuracao mudou: repita o preflight.');
    end
end
% Valide tudo antes de criar a saida ou iniciar a primeira simulacao.
aoi_pilot_plan();
info=struct('runtime',meta.runtime,'computer',computer,'cpu',getenv('PROCESSOR_IDENTIFIER'), ...
    'ram_gb','nao informado','disk_type','nao informado','onedrive_status','nao informado', ...
    'preflight_directory',preflight_dir,'preflight_source_sha256',meta.source_sha256);
names=fieldnames(machine_info);
allowed={'cpu','ram_gb','disk_type','onedrive_status'};
if ~all(ismember(names,allowed))
    error('aoi:MachineInfo','Use somente cpu, ram_gb, disk_type e onedrive_status.');
end
for k=1:numel(names),info.(names{k})=machine_info.(names{k});end
outdir=aoi_prepare_output_dir(outdir,'piloto_semana4');
aoi_write_json(fullfile(outdir,'ambiente_piloto.json'),info);
report=run_protocol('pilot',fullfile(outdir,'experiment'));
archive=[outdir '.zip'];
if exist(archive,'file'),error('aoi:OutputExists','ZIP ja existente.');end
zip(archive,{'*'},outdir);
fprintf('Piloto concluido. Preserve a pasta e envie: %s\n',archive);
end
