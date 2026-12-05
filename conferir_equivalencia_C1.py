"""Reproduz a comparação histórica MATLAB 1.1.1 x Octave 1.1.1.
Não executa o simulador. Compara todas as saídas CSV/JSON dos seis testes.
Somente runtime, executed_at e output_dir são metadados ignorados.
Uso: python conferir_equivalencia_C1.py --output novo_relatorio.json
"""
import argparse,csv,hashlib,json,math
from pathlib import Path
P=Path(__file__).resolve().parent
pa=argparse.ArgumentParser(description=__doc__)
pa.add_argument('--output',type=Path,required=True)
a=pa.parse_args()
left=P/'evidencias/semana3_1_1_1/matlab_R2024a_C1/executor'
right=P/'evidencias/semana3_1_1_1/octave_8_4_0_C1/executor'
ignored={'runtime','executed_at','output_dir'}
failures=[];leaves=0;counts={'.csv':0,'.json':0}
def normalize(x):
 if isinstance(x,dict):return {k:('<metadata>' if k in ignored else normalize(v)) for k,v in x.items()}
 if isinstance(x,list):return [normalize(v) for v in x]
 return x
def table(p):
 with p.open(newline='',encoding='utf-8') as f:t=list(csv.reader(f))
 if not t:return t
 if t[0] in (['parameter','value'],['quantity','value']):
  for row in t[1:]:
   if row[0] in ignored:row[1]='<metadata>'
 else:
  for j,k in enumerate(t[0]):
   if k in ignored:
    for row in t[1:]:row[j]='<metadata>'
 return t
def compare(x,y,path):
 global leaves
 if isinstance(x,dict) and isinstance(y,dict):
  if x.keys()!=y.keys():failures.append(path+': fields');return
  for k in x:compare(x[k],y[k],path+'.'+k)
 elif isinstance(x,list) and isinstance(y,list):
  if len(x)!=len(y):failures.append(path+': count');return
  for j,(u,v) in enumerate(zip(x,y)):compare(u,v,f'{path}[{j}]')
 else:
  leaves+=1
  if x!=y:failures.append(path+': value')
files=[]
lf={f.relative_to(left).as_posix():f for f in left.rglob('*') if f.is_file()}
rf={f.relative_to(right).as_posix():f for f in right.rglob('*') if f.is_file()}
assert lf.keys()==rf.keys(),'Different file sets'
for rel,l in sorted(lf.items()):
 r=rf[rel]
 files.append({'path':rel,'matlab_sha256':hashlib.sha256(l.read_bytes()).hexdigest(),'octave_sha256':hashlib.sha256(r.read_bytes()).hexdigest()})
 if l.suffix=='.csv':counts['.csv']+=1;compare(table(l),table(r),rel)
 elif l.suffix=='.json':counts['.json']+=1;compare(normalize(json.loads(l.read_text())),normalize(json.loads(r.read_text())),rel)
 else:compare(l.read_bytes(),r.read_bytes(),rel)
for p in [left,right]:
 s=json.loads((p/'protocol_status.json').read_text())
 assert s['execution']['code_version']=='semana3-1.1.1'
 assert s['execution']['source_sha256']=='81f3f763d2a1d2dc864a68ac0deb2c356b6654805a7872f3de9a14d4c2e3a7f6'
 assert s['executed_runs']==6 and s['status']=='passed' and s['sources_unchanged']
report={'passed':not failures,'scope':'Historical selftest 1.1.1 comparison only; no claim about new week4 source',
'csv_files':counts['.csv'],'json_files':counts['.json'],'leaf_comparisons':leaves,'ignored_metadata_fields':sorted(ignored),'failures':failures,
'checker_sha256':hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),'files':files}
with a.output.open('x',encoding='utf-8') as f:json.dump(report,f,ensure_ascii=False,indent=2);f.write('\n')
print(json.dumps({k:v for k,v in report.items() if k!='files'},ensure_ascii=False))
assert not failures
