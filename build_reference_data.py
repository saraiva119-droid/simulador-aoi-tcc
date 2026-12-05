"""Generate exact reference fixtures from analytic formulae and explicit manual traces.

This module does not import H5, the MATLAB implementation or a queue simulator.
The interval lists below are hand-derived; Fraction only checks their arithmetic.
Run from any directory. Inputs from week 2 are preserved with additive metadata.
"""
from copy import deepcopy
from fractions import Fraction as F
from pathlib import Path
import hashlib
import json
import re

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / 'reference_source/Dados_Verificacao_Semana2_v1_0.json'
TARGET = ROOT / 'data/Dados_Verificacao_Semana2.json'
Q = 1000


def ratio(x):
    x = F(x)
    return {'num': x.numerator, 'den': x.denominator}


def tick(x):
    q = F(str(x)) * Q
    assert q.denominator == 1
    return q.numerator


def cfg(TA=1000, TB=1000, p=100, phiB=0, t0=1000000,
        t1=11000000, L=(0, 1000, 2000, 4000, 6000), trace=False):
    return dict(I_tick=1000, TA_tick=TA, TB_tick=TB, p_tick=p,
                tauA_tick=100, tauB_tick=100, phiA_tick=0,
                phiB_tick=phiB, t0_tick=t0, t1_tick=t1, L_tick=list(L),
                record_trace=trace, trace_until_tick=t1 if trace else 0)


def explicit_metrics(segments, peaks, end_age, last_g, t0, t1, levels):
    """Arithmetic over manually specified (initial age, width) intervals.

    Segments and peaks use units of I, all arguments are exact rational strings.
    This routine does not derive intervals or renewal events from deliveries.
    """
    a_h = [(F(a), F(h)) for a, h in segments]
    w = F(t1-t0, Q)
    assert sum(h for a, h in a_h) == w
    area = sum(a*h + h*h/2 for a, h in a_h)
    pks = [F(x) for x in peaks]
    ex = [sum(max(F(0), min(h, a+h-F(L, Q))) for a, h in a_h)
          for L in levels]
    area2 = area * 2 * Q * Q
    assert area2.denominator == 1
    peak_sum = sum(pks) * Q
    assert peak_sum.denominator == 1
    ex_ticks = [v*Q for v in ex]
    assert all(v.denominator == 1 for v in ex_ticks)
    return dict(mean_I=ratio(area/w), peak_mean_I=ratio(sum(pks)/len(pks)),
                E=[ratio(x/w) for x in ex], renewals=len(pks),
                supremum_I=ratio(max([a+h for a, h in a_h] + [F(end_age)])),
                age_final_I=ratio(end_age), last_generated_tick=last_g,
                area2_tick2=area2.numerator,
                exceed_ticks=[v.numerator for v in ex_ticks],
                peak_sum_tick=peak_sum.numerator, peak_count=len(pks),
                window_ticks=t1-t0, defined_ticks=t1-t0, valid_window=True)


def periodic_metrics(D, t0, t1, levels):
    """Closed form for d_n=n+D, generated n, integer-length window endpoints."""
    D = F(D)
    w = F(t1-t0, Q)
    assert F(t0, Q).denominator == 1 and w.denominator == 1
    mean = D + F(1, 2)
    peak = D + 1
    # The newest received generation at the final time follows d_n <= t1.
    last_n = (F(t1, Q)-D).__floor__()
    final_age = F(t1, Q)-last_n
    ex = [max(F(0), min(F(1), D+1-F(L, Q))) for L in levels]
    return dict(mean_I=ratio(mean), peak_mean_I=ratio(peak),
                E=[ratio(x) for x in ex], renewals=w.numerator,
                supremum_I=ratio(peak), age_final_I=ratio(final_age),
                last_generated_tick=last_n*Q,
                area2_tick2=int(mean*w*2*Q*Q),
                exceed_ticks=[int(x*w*Q) for x in ex],
                peak_sum_tick=int(peak*w*Q), peak_count=w.numerator,
                window_ticks=t1-t0, defined_ticks=t1-t0, valid_window=True)


def counters(arrivals, completed, dropped, wa, wc, wd):
    return dict(arrivals=arrivals, completed=completed, dropped=dropped,
                window_arrivals=wa, window_completed=wc, window_dropped=wd)


def periodic_case(case_id, TA, TB, D):
    c = cfg(TA=TA, TB=TB)
    metrics = {stage: periodic_metrics(d, c['t0_tick'], c['t1_tick'], c['L_tick'])
               for stage, d in [('A', '0.1'), ('P', '0.2'), ('C', D)]}
    last_c = metrics['C']['last_generated_tick']//Q
    b_service = 10999 if TB == 1000 else -1
    expected = dict(
        metrics=metrics,
        final_state=[11000, -1, -1, -1, b_service, -1, last_c*Q],
        counters={'A': counters(11001, 11000, 0, 10000, 10000, 0),
                  'P': counters(11000, 11000, 0, 10000, 10000, 0),
                  'B': counters(11000, last_c+1, 0, 10000, 10000, 0)},
        delivery_formula={stage: dict(first_delivery_tick=tick(d),
                                     step_tick=Q, first_generated_tick=0,
                                     last_generated_tick=metrics[stage]['last_generated_tick'],
                                     total=metrics[stage]['last_generated_tick']//Q+1)
                          for stage, d in [('A', '0.1'), ('P', '0.2'), ('C', D)]})
    return dict(id=case_id, cfg=c,
                derivation='d_n=n+D; nenhuma mensagem descartada; intervalo efetivo I.',
                expected={pol: deepcopy(expected) for pol in ['FIFO', 'SUB']})


def state_vec(state):
    order = ['A_servico', 'A_espera', 'P_servico', 'P_espera',
             'B_servico', 'B_espera']
    values = [-1 if state[k] is None else int(state[k][1:]) for k in order]
    return values + [-1 if state['u_I'] is None else tick(state['u_I'])]


def enrich_manual_trace(block, events, c):
    """Count the supplied manual events, never generate a queue trajectory.

    Discard identities are read from the original Portuguese action text.
    Before/after states are the fixed, independently written week-2 trace.
    Counters follow the event ledger (generation, completion, explicit discard).
    """
    for pol in ['FIFO', 'SUB']:
        totals = [[0, 0, 0] for _ in range(3)]
        window = [[0, 0, 0] for _ in range(3)]
        at_t0 = [0, 0, 0]
        for raw, e in zip(block['eventos'], events):
            p = e[pol]
            p['counters_before'] = deepcopy(totals)
            p['window_counters_before'] = deepcopy(window)
            action = raw['politicas'][pol]['acao']
            # A delivery note may recall an earlier discard (C3 final fimB).
            # Only source/downstream admissions can discard at this event.
            if e['event'] not in ['geracao', 'fimA', 'fimP']:
                action = ''
            discarded = re.search(r'descarta\s+m(\d+)', action)
            if discarded is None:
                discarded = re.search(r'mensagem\s+m(\d+)\s+\S*\s*descartada', action)
            has_discard = re.search(r'\bdescart\w*', action) is not None
            assert bool(discarded) == has_discard, action
            p['discard_reason'] = ''
            p['discarded_seq'] = -1 if discarded is None else int(discarded.group(1))
            inc = [[0, 0, 0] for _ in range(3)]
            if e['event'] == 'geracao':
                inc[0][0] = 1
                if has_discard:
                    inc[0][2] = 1
                    p['discard_reason'] = 'espera_A_cheia'
            elif e['event'] == 'fimA':
                inc[0][1] = inc[1][0] = 1
                if has_discard:
                    inc[1][2] = 1
                    p['discard_reason'] = ('espera_P_cheia_FIFO' if pol == 'FIFO'
                                           else 'substituicao_na_espera_P')
            elif e['event'] == 'fimP':
                inc[1][1] = inc[2][0] = 1
                if has_discard:
                    inc[2][2] = 1
                    p['discard_reason'] = 'espera_B_cheia'
            elif e['event'] == 'fimB':
                inc[2][1] = 1
            for stage in range(3):
                for kind in range(3):
                    totals[stage][kind] += inc[stage][kind]
                    if c['t0_tick'] < e['t_tick'] <= c['t1_tick']:
                        window[stage][kind] += inc[stage][kind]
            occupied = [sum(v >= 0 for v in p['after'][2*s:2*s+2]) for s in range(3)]
            residual = [totals[s][0]-totals[s][1]-totals[s][2]-occupied[s]
                        for s in range(3)]
            assert residual == [0, 0, 0], (e['event_id'], pol)
            if e['t_tick'] <= c['t0_tick']:
                at_t0 = occupied
            window_residual = [window[s][0]-window[s][1]-window[s][2]
                               -occupied[s]+at_t0[s] for s in range(3)]
            assert window_residual == [0, 0, 0]
            p['counters_after'] = deepcopy(totals)
            p['window_counters_after'] = deepcopy(window)
            p['balance_residual_after'] = residual
            p['window_balance_residual_after'] = window_residual
            p['occupied_at_t0'] = deepcopy(at_t0)

    groups = []
    for t in sorted({e['t_tick'] for e in events}):
        es = [e for e in events if e['t_tick'] == t]
        kinds = {e['event'] for e in es}
        flags = dict(PB={'fimP', 'oppB'} <= kinds,
                     AP={'fimP', 'fimA'} <= kinds,
                     GA={'geracao', 'oppA'} <= kinds)
        flags['GA_full'] = flags['GA'] and es[0]['FIFO']['before'][1] >= 0
        assert flags['GA_full'] == (flags['GA'] and es[0]['SUB']['before'][1] >= 0)
        if any(flags.values()):
            groups.append(dict(t_tick=t, **flags,
                first_event_id=es[0]['event_id'], last_event_id=es[-1]['event_id'],
                **{pol: dict(before=es[0][pol]['before'], after_group=es[-1][pol]['after'])
                   for pol in ['FIFO', 'SUB']}))
    co = {f: sum(g[f] for g in groups) for f in ['PB', 'AP', 'GA', 'GA_full']}
    co.update({f+'_window': sum(g[f] for g in groups if c['t0_tick'] < g['t_tick'] <= c['t1_tick'])
               for f in ['PB', 'AP', 'GA', 'GA_full']})
    pt = [e['t_tick'] for e in events if e['event']=='fimP' and e['t_tick']>c['t0_tick']]
    at = [e['t_tick'] for e in events if e['event']=='fimA']
    prev = [(t-c['phiB_tick']) % c['TB_tick'] for t in pt if t >= c['phiB_tick']]
    nxt = [((c['phiB_tick']-t) % c['TB_tick']) if t>=c['phiB_tick']
           else c['phiB_tick']-t for t in pt]
    gaps = dict(PB_previous_min_tick=min(prev), PB_next_min_tick=min(nxt),
                AP_min_tick=min(abs(p-a) for p in pt for a in at))
    n = len(events)
    ns = sum(e['event'] in ['fimA','fimP','fimB'] for e in events)
    return dict(id=block['id'], coincidences=co, gaps=gaps,
        diagnostics=dict(event_count=n, balance_checks=3*n, uniqueness_checks=n,
            capacity_checks=n, service_checks=ns, delivery_order_checks=ns, trace_records=n),
        coincidence_groups=groups,
        provenance='Contagem dos horários, eventos, estados e ações dos traços manuais '
        'C1–C3 do JSON original v1.0; nenhuma saída MATLAB/Octave/H5 foi importada. '
        'Descartes são lidos das ações textuais. Folgas usam términos e grade de B '
        'explicitados no traço. Balancos são identidades sobre os estados fornecidos.')


def main():
    original = json.loads(SOURCE.read_text())
    data = deepcopy(original)
    history = data['metadata'].setdefault('historico', [])
    history.append({'versao_anterior': original['metadata']['versao'],
                    'sha256_arquivo_anterior': hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
                    'versao': '1.1', 'data': '2026-09-27',
                    'alteracoes': 'Adição de ticks, frações e bloco automation; V4 e V7; '
                    'três pontos V1/V2; V6 e variante; correção textual de oportunidades vazias. '
                    'Valores esperados derivados de fórmulas e intervalos manuais; '
                    'as frações de V7 no consumidor já constavam em F5/H5.'})
    history.append({'versao_anterior': '1.1', 'versao': '1.2', 'data': '2026-09-28',
                    'alteracoes': 'Contadores e motivos dos descartes derivados dos eventos '
                    'manuais C1–C3; diagnósticos e transições de coincidência no JSON; '
                    'procedência de V7 explicitada e caminho de saída relativo. '
                    'Valores esperados de métricas e estados da v1.1 preservados.'})
    data['metadata']['versao'] = '1.2'
    data['metadata']['schema_automation'] = 1
    data['metadata']['base_historica'] = original['metadata']['base']
    data['metadata']['arquivo_humano_historico'] = original['metadata']['arquivo_humano']
    data['metadata']['base'] = ('Projeto_Pesquisa_TCC_AoI_Terceira_Revisao.docx, '
                              'nota da semana 3 e Especificacao_TCC_AoI_v1_2.docx.')
    data['metadata']['arquivo_humano'] = 'Caderno_Semana2_Verificacao_e_Revisao_v1_1.docx'
    data['metadata']['base_semana3'] = ('Especificacao_TCC_AoI_v1_2.docx, revista após F5; '
                                      'as regras de eventos e capacidade foram preservadas da v1.1.')
    data['metadata']['unidade_tempos'] = ('Blocos de leitura humana: tempos normalizados por I, '
                                        'com decimais em strings; bloco automation: tempos em ticks '
                                        'inteiros de δ=0,001 I (1000 ticks=I), métricas normalizadas '
                                        'como frações exatas {num,den}.')

    trace_cases = []
    trace_diagnostics = []
    corrections = []
    for cid in ['C1', 'C2', 'C3']:
        block = data[cid]
        ps = block['parametros']
        block['parametros_ticks'] = {
            ('I_tick' if k == 'I' else k.replace('_I', '_tick')): tick(v)
            for k, v in ps.items() if isinstance(v, str)}
        evs = []
        for i, e in enumerate(block['eventos']):
            e['t_tick'] = tick(e['t_I'])
            ev = {'event_id': i, 't_tick': e['t_tick'], 'event': e['evento']}
            for pol in ['FIFO', 'SUB']:
                p = e['politicas'][pol]
                if e['evento'] == 'oppB' and p['antes']['B_espera'] is None:
                    corrected = 'Oportunidade não utilizada: espera de B vazia.'
                    if p['acao'] != corrected:
                        corrections.append(dict(caso=cid, evento=i, politica=pol,
                                                anterior=p['acao'], atual=corrected))
                        p['acao'] = corrected
                ev[pol] = {'before': state_vec(p['antes']), 'after': state_vec(p['depois'])}
            evs.append(ev)
        c = cfg(TA=tick(ps['TA_I']), TB=tick(ps['TB_I']), p=tick(ps['p_I']),
                phiB=tick(ps['phiB_I']), t0=0, t1=evs[-1]['t_tick'], trace=True)
        trace_diagnostics.append(enrich_manual_trace(block, evs, c))
        trace_cases.append({'id': cid, 'cfg': c, 'events': evs})

    sim_cases = [periodic_case('V1', 1000, 1000, '1.1'),
                 periodic_case('V2', 500, 500, '0.6'),
                 periodic_case('V4_TA0500', 500, 1000, '1.1'),
                 periodic_case('V4_TA1000', 1000, 1000, '1.1')]
    for cid in ['V1', 'V2']:
        case = next(v for v in sim_cases if v['id'] == cid)
        data[cid]['parametros_ticks'] = case['cfg']
        data[cid]['resultados_tres_pontos_exatos'] = case['expected']['FIFO']['metrics']
    data['V4'] = {'id': 'V4', 'natureza': 'Equivalência analítica da sequência de entregas.',
                  'comparacao': 'T_A=0,5 I versus T_A=I, mantendo T_B=I, p=0,1 I e fases zero.',
                  'derivacao': 'As gerações em nI encontram uma oportunidade de A nas duas configurações. '
                  'Oportunidades intermediárias com espera vazia não mudam as sequências A, P ou C.',
                  'casos_automation': ['V4_TA0500', 'V4_TA1000']}

    metric_cases = []
    for name, t1 in [('V6', 6000), ('V6_tail', 6500)]:
        c = cfg(t0=3000, t1=t1, L=(0, 1000, 2000, 3000, 4000))
        expected = {}
        for pol in ['FIFO', 'SUB']:
            segments = [('2' if pol == 'FIFO' else '1', '2'), ('1', '1')]
            if t1 == 6500:
                segments += [('1', '0.5')]
            expected[pol] = explicit_metrics(
                segments, ['4' if pol == 'FIFO' else '3', '2'],
                '1' if t1 == 6000 else '1.5', 5000, 3000, t1, c['L_tick'])
        metric_cases.append(dict(id=name, cfg=c,
             deliveries={'FIFO': [[1000, 0], [3000, 1000], [5000, 4000], [6000, 5000]],
                         'SUB': [[1000, 0], [3000, 2000], [5000, 4000], [6000, 5000]]},
             expected=expected))
    data['V6']['resultados_exatos'] = metric_cases[0]['expected']
    data['V6']['variante_sem_evento_final']['resultados_exatos'] = metric_cases[1]['expected']

    # V7 follows the case proposed in F5/H5. Its consumer fractions were
    # already supplied there; the intervals below rederive them explicitly.
    # A/P observation intervals and their metrics are an additional derivation.
    # V7 manually extends C1 from 7.6 to 9.6. At 8.85 A completes m8:
    # FIFO rejects m8; SUB replaces the waiting m7. At 8.9 P sends m4/m6
    # to B and starts m7/m8. B delivers m4/m6 at 9.6. Message m9 waits at A.
    c7 = cfg(TA=1250, TB=1000, p=2200, phiB=500, t0=3000, t1=9600,
             L=(4000, 6000))
    A_segments = [('1', '0.85'), ('0.85', '1.25'), ('1.1', '1.25'),
                  ('0.35', '1.25'), ('0.6', '1.25'), ('0.85', '0.75')]
    A_peaks = ['1.85', '2.1', '2.35', '1.6', '1.85']
    deliveries_A = [[100, 0], [1350, 1000], [2600, 2000], [3850, 3000],
                    [5100, 4000], [6350, 6000], [7600, 7000], [8850, 8000]]
    expected7 = {}
    manual7 = {}
    for pol in ['FIFO', 'SUB']:
        P_segments = [('3', '1.5'), ('3.5', '2.2'),
                      ('4.7' if pol == 'FIFO' else '3.7', '2.2'),
                      ('4.9' if pol == 'FIFO' else '2.9', '0.7')]
        P_peaks = ['4.5', '5.7', '6.9' if pol == 'FIFO' else '5.9']
        C_segments = [('3', '1.6'), ('3.6', '3'),
                      ('5.6' if pol == 'FIFO' else '4.6', '2')]
        C_peaks = ['4.6', '6.6', '7.6' if pol == 'FIFO' else '6.6']
        lastg = 4000 if pol == 'FIFO' else 6000
        end_age = '5.6' if pol == 'FIFO' else '3.6'
        metrics = {
            'A': explicit_metrics(A_segments, A_peaks, '1.6', 8000,
                                  3000, 9600, c7['L_tick']),
            'P': explicit_metrics(P_segments, P_peaks, end_age, lastg,
                                  3000, 9600, c7['L_tick']),
            'C': explicit_metrics(C_segments, C_peaks, end_age, lastg,
                                  3000, 9600, c7['L_tick'])}
        expected7[pol] = dict(metrics=metrics,
            final_state=[-1, 9, 7 if pol == 'FIFO' else 8, -1, -1, -1, lastg],
            counters={'A': counters(10, 8, 1, 6, 5, 1),
                      'P': counters(8, 4, 3, 5, 3, 3),
                      'B': counters(4, 4, 0, 3, 3, 0)},
            deliveries={'A': deliveries_A,
                        'P': [[2300, 0], [4500, 1000],
                              [6700, 2000 if pol == 'FIFO' else 3000], [8900, lastg]],
                        'C': [[2600, 0], [4600, 1000],
                              [7600, 2000 if pol == 'FIFO' else 3000], [9600, lastg]]})
        manual7[pol] = {'segments_I': {'A': A_segments, 'P': P_segments, 'C': C_segments},
                        'peaks_I': {'A': A_peaks, 'P': P_peaks, 'C': C_peaks}}
    sim_cases.append(dict(id='V7', cfg=c7, expected=expected7,
                         derivation='C1 estendido manualmente até 9,6 I; intervalos em manual_derivation.',
                         manual_derivation=manual7))
    data['V7'] = {'id': 'V7', 'natureza': 'Caso integrado derivado à mão, estendendo C1 até 9,6 I.',
                  'parametros_ticks': c7, 'resultados_exatos': expected7,
                  'derivacao_intervalos': manual7,
                  'estado_final': 'Em 9,6 I, m9 aguarda em A; P serve m7 (FIFO) ou m8 (SUB). '
                  'A entrega de B atualiza o consumidor para m4 ou m6 e entra na média de pico, '
                  'sem área após o limite final da janela.'}
    data['V7']['procedencia'] = ('Caso V7 e frações esperadas no consumidor propostos em '
        'F5_Parecer_Semana2/H5_Conferencia_Semana2. Aqui os intervalos do consumidor '
        'foram rederivados explicitamente e suas frações conferidas por aritmética racional. '
        'Os intervalos e resultados nos pontos A/P são derivações próprias adicionais. '
        'Não se importam saídas de execução do simulador nem de H5 para gerar este JSON.')

    automation = dict(schema_version=1, ticks_per_I=1000,
        state_order=['A_s', 'A_w', 'P_s', 'P_w', 'B_s', 'B_w', 'uC_tick'],
        empty_state_value=-1, policies=['FIFO', 'SUB'],
        fraction_schema={'num': 'integer numerator', 'den': 'positive integer denominator'},
        metric_E_order='Same order as case.cfg.L_tick.',
        simulation_cases=sim_cases, metric_cases=metric_cases, trace_cases=trace_cases,
        trace_diagnostics=trace_diagnostics,
        comparison_cases=[dict(id='V4_equivalence', left='V4_TA0500', right='V4_TA1000',
                              policies=['FIFO', 'SUB'], identical=['deliveries.A', 'deliveries.P',
                                        'deliveries.C', 'metrics.A', 'metrics.P', 'metrics.C'])],
        policy_invariants=[
            {'case_ids': ['V1', 'V2', 'V4_TA0500', 'V4_TA1000'],
             'rule': 'FIFO and SUB have identical deliveries, metrics and counters.'},
            {'case_ids': ['V7'], 'rule': 'Delivery times A/P/C agree; generated timestamps in SUB >= FIFO.'}],
        tolerances={'fraction_to_float_absolute_I': 1e-9,
                    'fraction_to_float_absolute_probability': 1e-9,
                    'integer_fields': 'exact'},
        counts={'trace_cases': 3, 'trace_events': 108, 'simulation_cases': 5,
                'simulation_policy_runs': 10, 'isolated_metric_cases': 2,
                'isolated_metric_policy_runs': 4,
                'metrics_observations': 34,
                'manual_counter_fields_per_event': 18,
                'trace_counter_policy_events': 216},
        provenance='Fórmulas periódicas e traços/intervalos explícitos derivados à mão. '
                   'V7 consumidor: caso e frações de F5/H5, com intervalos rederivados. '
                   'V7 pontos A/P: derivações próprias. Nenhuma saída de execução '
                   'de H5 ou da implementação sob teste foi importada.')
    data['automation'] = automation
    data['metadata']['correcoes_textuais'] = corrections

    # Fixed exact expectations independent from the arithmetic helper output.
    assert expected7['FIFO']['metrics']['C']['mean_I'] == ratio(F(1729, 330))
    assert expected7['SUB']['metrics']['C']['mean_I'] == ratio(F(543, 110))
    assert expected7['FIFO']['metrics']['C']['peak_mean_I'] == ratio(F(94, 15))
    assert expected7['SUB']['metrics']['C']['peak_mean_I'] == ratio(F(89, 15))
    assert expected7['FIFO']['metrics']['C']['E'] == [ratio(F(26, 33)), ratio(F(1, 3))]
    assert expected7['SUB']['metrics']['C']['E'] == [ratio(F(26, 33)), ratio(F(2, 11))]
    assert sum(len(t['events']) for t in trace_cases) == 108
    for c in sim_cases:
        for pol, expected in c['expected'].items():
            if 'counters' in expected:
                s = expected['final_state']
                for stage, (a, b) in {'A': (0, 1), 'P': (2, 3), 'B': (4, 5)}.items():
                    ct = expected['counters'][stage]
                    assert ct['arrivals'] == ct['completed']+ct['dropped']+(s[a]>=0)+(s[b]>=0)
    # Confirm preservation of every original event time and state, aside from added fields.
    for cid in ['C1', 'C2', 'C3']:
        for old, new in zip(original[cid]['eventos'], data[cid]['eventos']):
            assert old['t_I'] == new['t_I'] and old['evento'] == new['evento']
            for pol in ['FIFO', 'SUB']:
                for key in ['antes', 'depois']:
                    assert old['politicas'][pol][key] == new['politicas'][pol][key]
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    TARGET.write_text(json.dumps(data, ensure_ascii=False, indent=2)+'\n')
    report = dict(status='PASS', input_sha256=hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
                  output_sha256=hashlib.sha256(TARGET.read_bytes()).hexdigest(),
                  output=TARGET.relative_to(ROOT).as_posix(), counts=automation['counts'],
                  textual_corrections=corrections,
                  V7_expected=expected7,
                  checks=['Exact rational interval arithmetic; durations close each window.',
                          '108 original event times and before/after states preserved.',
                          'Counters, discard reasons and balances from 216 manual policy events.',
                          'Coincidence diagnostics and transitions from the original manual trace.',
                          'Final message balances in 10 simulation policy cases.',
                          'V7 consumer fractions from F5/H5 rederived from explicit intervals; A/P derived separately.'])
    (ROOT/'reference_data_checks.json').write_text(json.dumps(report, ensure_ascii=False, indent=2)+'\n')
    print(json.dumps({k: report[k] for k in ['status', 'output', 'counts']}, ensure_ascii=False))


if __name__ == '__main__':
    main()
