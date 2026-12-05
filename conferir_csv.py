"""Confere os CSVs de V7 contra os valores independentes do JSON.
Execute apos run_week3_demo: python conferir_csv.py --results-dir results/<execucao>/demo_V7
Usa apenas a biblioteca padrao do Python.
"""
import csv
import json
import argparse
import hashlib
import sys
from datetime import datetime, timezone
from pathlib import Path

root = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--results-dir', type=Path, required=True)
parser.add_argument('--output', type=Path)
parser.add_argument('--expected-code-version', help='Versao da evidencia a conferir; por padrao usa a versao registrada no FIFO e exige igualdade no SUB.')
args = parser.parse_args()
data = json.loads((root / 'data/Dados_Verificacao_Semana2.json').read_text())
fixture_hash = hashlib.sha256((root / 'data/Dados_Verificacao_Semana2.json').read_bytes()).hexdigest()
case = next(x for x in data['automation']['simulation_cases'] if x['id'] == 'V7')
checks = 0
provenance = {}
expected_version = args.expected_code_version
for policy in ('FIFO', 'SUB'):
    folder = args.results_dir / policy
    def rows(suffix):
        with (folder / f'V7_{policy}_{suffix}.csv').open(encoding='utf-8', newline='') as f:
            return list(csv.DictReader(f))
    cfg = {x['parameter']: x['value'] for x in rows('config')}
    if expected_version is None:
        expected_version = cfg.get('code_version')
    assert expected_version and cfg['code_version'] == expected_version and cfg['spec_version'] == '1.2'
    checks += 2
    assert cfg['run_id'] == f'V7_{policy}' and cfg['pair_id'] == 'V7'
    checks += 2
    for field in ('runtime', 'executed_at', 'source_sha256', 'fixture_sha256'):
        assert cfg.get(field), field
        checks += 1
    assert cfg['fixture_sha256'] == fixture_hash
    checks += 1
    provenance[policy] = {k: cfg.get(k) for k in ('runtime', 'executed_at', 'code_version',
                         'source_sha256', 'fixture_sha256', 'provenance_stage')}
    summary = rows('summary')
    assert len(summary) == 3
    checks += 1
    for row in summary:
        expected = case['expected'][policy]['metrics'][row['observation']]
        for key in ('mean_I', 'peak_mean_I', 'supremum_I', 'age_final_I'):
            val = expected[key]
            assert abs(float(row[key]) - val['num']/val['den']) < 1e-9
            checks += 1
        for key in ('renewals', 'peak_count', 'peak_sum_tick', 'last_generated_tick',
                    'area2_tick2', 'window_ticks', 'defined_ticks'):
            assert int(row[key]) == expected[key]
            checks += 1
    deliveries = rows('deliveries')
    for point, expected in case['expected'][policy]['deliveries'].items():
        actual = [[int(x['delivery_tick']), int(x['generated_tick'])]
                  for x in deliveries if x['observation'] == point]
        assert actual == expected
        checks += 1
    trace = rows('trace')
    assert int(trace[-1]['t_tick']) == 9600 and trace[-1]['event'] == 'fimB'
    checks += 1
    for row in rows('exceedance'):
        idx = case['cfg']['L_tick'].index(int(row['L_tick']))
        val = case['expected'][policy]['metrics'][row['observation']]['E'][idx]
        assert abs(float(row['E']) - val['num']/val['den']) < 1e-9
        checks += 1

result = {'passed': True, 'checks': checks,
          'checker_runtime': 'Python ' + sys.version.split()[0],
          'checked_at': datetime.now(timezone.utc).isoformat(),
          'simulation_provenance': provenance,
          'fixture_sha256': fixture_hash,
          'expected_code_version': expected_version,
          'checker_sha256': hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
          'scope': 'V7 exported config, metrics, deliveries, exceedances, final delivery; independent expected JSON'}
output = args.output or args.results_dir / 'conferencia_csv.json'
with output.open('x', encoding='utf-8') as f:
    json.dump(result, f, indent=2)
    f.write('\n')
print(f'CSV aprovado: {checks} conferencias')
