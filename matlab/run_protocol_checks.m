function report = run_protocol_checks()
%RUN_PROTOCOL_CHECKS Verifica estrutura do plano sem simular a grade.
p = aoi_protocol_plan(); checks = 0;
check(numel(p.base_pairs)==90,'90 configuracoes originais');
check(numel(p.fixed_pairs)==277 && p.fixed_run_count==554,'277 pares fixos');
check(isnan(p.total_runs) && isnan(p.conditional_pair_count),'K e total ainda desconhecidos');
check(~p.full_grid_executed,'planejamento nao declara execucao');
check(numel(unique({p.fixed_pairs.pair_id}))==277,'identificadores unicos');
check(sum(strcmp({p.fixed_pairs.family},'baseline'))==90,'90 pares originais');
check(sum(strcmp({p.fixed_pairs.family},'pminus'))==90,'90 pares p menos');
check(sum(strcmp({p.fixed_pairs.family},'pplus'))==90,'90 pares p mais');
check(sum(strcmp({p.fixed_pairs.family},'horizon'))==6,'seis pares horizonte');
check(sum(strcmp({p.fixed_pairs.family},'phaseplus'))==1,'um par fase positiva');
for k = 1:numel(p.fixed_pairs)
    q = p.fixed_pairs(k); c = aoi_validate_config(q.cfg);
    idx = find(strcmp({p.base_pairs.base_id},q.base_id));
    check(numel(idx)==1,'correspondente original unico');
    b = p.base_pairs(idx).cfg;
    check(c.TA_tick==b.TA_tick && c.TB_tick==b.TB_tick,'periodos preservados');
    switch q.family
        case 'baseline'
            check(c.p_tick==b.p_tick && c.phiB_tick==b.phiB_tick && ...
                c.t1_tick==int64(11000000),'configuracao original');
        case {'pminus','pplus'}
            check(c.p_tick-b.p_tick==int64(q.direction*10) && ...
                c.phiB_tick==b.phiB_tick && c.t1_tick==b.t1_tick, ...
                'perturbacao de p sem cruzamento com fase');
        case 'horizon'
            check(c.p_tick==b.p_tick && c.phiB_tick==b.phiB_tick && ...
                c.t0_tick==b.t0_tick && c.t1_tick==int64(21000000), ...
                'horizonte estendido com t0 fixo');
        case 'phaseplus'
            check(c.p_tick==int64(2200) && c.TA_tick==int64(1250) && ...
                c.TB_tick==int64(1000) && c.phiB_tick==int64(501), ...
                'fase positiva apenas no caso designado');
    end
end
for K = [0 1 10 90]
    m = aoi_protocol_manifest(K);
    check(m.total_runs==554+2*K && m.phase_negative_runs==2*K, ...
        'total deriva de K sem fixar 574');
end
% Consolidacao numerica dirigida, sem campanhas ou dinamica sintetizada.
b = metric_fixture(10,8); minus = metric_fixture(9.9,8.1); plus = metric_fixture(10.2,8.3);
r = aoi_protocol_sensitivity(b,minus,plus,'p',0.05,0.01);
check(size(r,2)==18,'schema sensibilidade sem derivada nao prevista');
entities = {'FIFO','SUB','GAIN'};
expected = [-0.05 -0.20 0.15];
classes = {'bilateral_sinais_opostos','bilateral_mesmo_sinal','bilateral_mesmo_sinal'};
for k = 1:3
    idx = find(strcmp(r(:,3),entities{k}) & strcmp(r(:,4),'C') & strcmp(r(:,5),'mean_I'));
    check(numel(idx)==1,'uma linha de media para cada politica/ganho');
    check(abs(r{idx,12}-expected(k))<1e-10,'desvio central M0 menos media perturbada');
    check(strcmp(r{idx,16},classes{k}),'classe especifica de FIFO SUB e ganho');
end
q = aoi_protocol_sensitivity(b,minus,[],'phaseB',0.01,0.001);
idx = find(strcmp(q(:,3),'FIFO') & strcmp(q(:,4),'C') & strcmp(q(:,5),'mean_I'));
check(isnan(q{idx,9}) && isnan(q{idx,11}) && isnan(q{idx,12}), ...
    'fase positiva ausente preservada como NaN');
check(strcmp(q{idx,16},'one_direction_test_only') && q{idx,17} && ~q{idx,18}, ...
    'nao classificar teste unilateral como par bilateral');
check(q{idx,15} && q{idx,14}==0.01,'flag e limiar da fase');
% Dois casos adicionais cobrem as outras classes das quatro previstas.
tiny = metric_fixture(10.01,8.005);
u = aoi_protocol_sensitivity(b,minus,tiny,'p',0.05,0.01);
idx = find(strcmp(u(:,3),'FIFO') & strcmp(u(:,4),'C') & strcmp(u(:,5),'mean_I'));
check(strcmp(u{idx,16},'unilateral'),'classe unilateral');
u = aoi_protocol_sensitivity(b,tiny,tiny,'p',0.05,0.01);
idx = find(strcmp(u(:,3),'FIFO') & strcmp(u(:,4),'C') & strcmp(u(:,5),'mean_I'));
check(strcmp(u{idx,16},'abaixo_limiar'),'classe abaixo do limiar');
% Limite ausente alem do supremo pode ser completado exatamente com E=0.
wide = b; wide.cfg.L_tick = int64([0 250 500]);
for name = {'FIFO','SUB'}
    for obs = {'A','P','C'}
        wide.(name{1}).metrics.(obs{1}).E = [1 0.5 0];
    end
end
u = aoi_protocol_sensitivity(b,wide,wide,'p',0.05,0.01);
idx = find(strcmp(u(:,3),'FIFO') & strcmp(u(:,4),'C') & strcmp(u(:,5),'E') & cellfun(@(v) isequal(v,500),u(:,6)));
check(numel(idx)==1 && u{idx,8}==0,'completar E por supremo inteiro exato');
report = struct('status','passed','checks',checks,'failures',{{}}, ...
    'simulation_runs',0,'full_grid_executed',false, ...
    'scope','Structural plan checks only; no full-campaign numerical validation.');
fprintf('PLANO: %d conferencias aprovadas; zero simulacoes.\n',checks);
    function check(condition,label)
        checks = checks+1;
        if ~condition, error('aoi:ProtocolPlanCheck','Falhou: %s.',label); end
    end
end

function r = metric_fixture(f,s)
r = struct('base_id','directed_fixture','cfg',struct('I_tick',int64(1000), ...
    'L_tick',int64([0 250])),'FIFO',struct(),'SUB',struct());
values = [f s]; policies = {'FIFO','SUB'};
for k = 1:2
    % Numeros auxiliares independentes da dinamica: exercitam apenas a
    % algebra da consolidacao. Nao representam resultados experimentais.
    m = struct('mean_I',values(k),'peak_mean_I',values(k)+1, ...
        'supremum_I',0.5,'supremum_tick',int64(500),'E',[1 0.5]);
    r.(policies{k}).metrics = struct('A',m,'P',m,'C',m);
end
end
