function cfg = aoi_default_config()
%AOI_DEFAULT_CONFIG Parametros padrao da cadeia deterministica A -> P -> B.
%   Um tick representa 0,001 I. Os horarios sao inteiros, mas a integral da
%   idade entre entregas e continua. Altere os campos antes de simular.

cfg.I_tick = int64(1000);
cfg.TA_tick = int64(1250);
cfg.TB_tick = int64(1000);
cfg.p_tick = int64(2200);
cfg.tauA_tick = int64(100);
cfg.tauB_tick = int64(100);
cfg.phiA_tick = int64(0);
cfg.phiB_tick = int64(500);
cfg.t0_tick = int64(1000000);
cfg.t1_tick = int64(11000000);
cfg.L_tick = int64(0:250:16000);
cfg.policy = 'FIFO';
cfg.record_trace = false;
cfg.trace_until_tick = int64(0);
v = aoi_version();
cfg.code_version = v.code_version;
cfg.spec_version = v.spec_version;
end
