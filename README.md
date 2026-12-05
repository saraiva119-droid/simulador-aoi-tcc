# Simulador de idade da informação em uma cadeia de enlaces heterogêneos

Código do simulador usado no Trabalho de Conclusão de Curso **"Interoperabilidade entre sistemas de armas em operações conjuntas: avaliação da atualidade da informação em uma cadeia de enlaces heterogêneos"**, apresentado ao Centro de Instrução Almirante Alexandrino (CIAA), Marinha do Brasil, no Curso de Aperfeiçoamento Avançado em Sistema de Armas (2026).

Versão do código: **1.0**, congelada em 28/09/2026. É a versão que gerou todos os resultados do TCC. Internamente, o código e os arquivos de resultados registram essa versão com o identificador `semana4-1.0` (função `aoi_version.m` e coluna `code_version` dos CSVs); o identificador foi mantido porque faz parte das fontes conferidas pelos hashes.

## O que o simulador faz

O simulador mede a **idade da informação** (AoI, do inglês *Age of Information*) em uma cadeia genérica com quatro elementos:

```
fonte → enlace A → processador P → enlace B → consumidor C
```

- A fonte gera uma mensagem a cada intervalo **I**, que é a unidade de tempo de todo o modelo.
- Os enlaces só transmitem em **oportunidades periódicas** (períodos TA e TB, com fase de B igual a zero ou a meio período). Cada transmissão dura 0,1 I.
- O processador tem tempo de processamento fixo **p**.
- Cada etapa comporta uma mensagem em serviço e uma em espera.

Cada configuração é executada duas vezes, mudando só a regra de espera do processador:

- **FIFO**: conserva a mensagem que já aguardava e descarta a recém-chegada;
- **substituição**: troca a mensagem em espera pela mais recente.

A simulação é **determinística** e de **eventos discretos**: não há sorteios, e o programa avança de um evento ao seguinte. Os tempos são inteiros em *ticks* de 0,001 I, o que permite identificar exatamente os eventos simultâneos, tratados numa ordem fixa. O instante original de geração acompanha cada mensagem até o destino.

As medidas calculadas na saída de A, na saída de P e no consumidor C são:

- **idade média**;
- **idade média de pico**;
- **fração do tempo acima de um limite**, E(L).

## Requisitos

- **MATLAB R2024a**. A campanha completa foi executada nessa versão.
- Durante o desenvolvimento, verificações locais também foram feitas no GNU Octave 8.4. A campanha de resultados, porém, só foi executada no MATLAB.
- **Python 3** (opcional), apenas para os scripts de conferência (`verificar_hashes.py`, `conferir_csv.py` etc.).

## Estrutura

| Caminho | Conteúdo |
|---|---|
| `matlab/` | Funções do simulador: motor de eventos (`aoi_simulate.m`), medidas (`aoi_metrics.m`), comparação entre regras (`aoi_compare_policies.m`), protocolo experimental (`run_protocol.m`) e utilitários de registro e hashes. |
| `run_all_week3.m` | Suíte de verificação do modelo (critérios V1 a V7). |
| `run_week4_preflight.m` | Conferência do planejamento e execuções curtas de integração, sem a grade científica. |
| `run_week4_pilot.m` | Piloto de 10 pares descrito no TCC. |
| `data/` | Dados de referência usados pelos testes de verificação. |
| `reference_source/`, `build_reference_data.py` | Fonte e gerador dos dados de referência. |
| `protocolo_piloto/` | Configurações e plano do piloto. |
| `resultados/campanha_01/` | Resultados consolidados da campanha completa (287 pares, 574 execuções). |
| `SHA256SUMS_fontes.txt`, `verificar_hashes.py` | Hashes das 28 fontes congeladas e script de conferência. |

## Como executar

Extraia o repositório em uma pasta local de caminho curto, por exemplo `C:\AoI10`. Evite pastas sincronizadas com nuvem durante a campanha.

**1. Verificação do modelo** (alguns minutos):

```matlab
cd('C:\AoI10')
clear functions
run_all_week3
```

**2. Conferência de integração** (sem a grade científica):

```matlab
run_week4_preflight
```

**3. Campanha completa** (90 configurações, testes de sensibilidade e de duração da janela; 554 + 2K execuções):

```matlab
cd('C:\AoI10')
clear functions
addpath('matlab')
r = run_protocol('full','C:\AoI10\results\campanha_01');
```

- A pasta de saída não pode existir antes da execução.
- No computador do autor, a campanha levou cerca de 6 horas.
- Recomenda-se ao menos 20 GB livres em disco.
- Não há retomada automática. Se houver interrupção, preserve a pasta parcial e repita a campanha inteira em uma pasta nova.

Outros modos de `run_protocol`:

- `'plan'`: só exibe o planejamento;
- `'selftest'`: 3 pares curtos;
- `'integration'`: 6 pares curtos;
- `'pilot'`: os 10 pares do piloto.

## Resultados incluídos

`resultados/campanha_01/` contém os consolidados da campanha executada em 28/09/2026 (status `passed`, K = 10, 287 pares e 574 execuções):

- `summary.csv`: medidas por par, regra e ponto de observação (A, P e C);
- `exceedance.csv`: E(L) para limites de 0 a 16 I, em passos de 0,25 I;
- `sensitivity.csv`: testes com processamento ±0,01 I;
- `phase_normalized.csv`, `phase_delivery_shifts.csv.gz`, `phase_delivery_histogram.csv`: testes de fase de B;
- `horizon_comparison.csv`: teste de duração da janela;
- `run_costs.csv`, `pair_costs.csv`: tempos de execução;
- `protocol_plan.json`, `protocol_status.json`: plano e estado final da campanha.

Cada CSV tem um arquivo `.integrity.json` com o tamanho e o SHA-256 esperados. O `phase_delivery_shifts.csv` (cerca de 44 MB) foi compactado em `.gz`, para caber no limite de envio do GitHub. A conferência é feita sobre o conteúdo descompactado.

## Conferência de integridade

```bash
python3 verificar_hashes.py
```

O script recalcula:

- o SHA-256 das 28 fontes e o agregado registrado no congelamento (`59418e1a…1bcb`), o mesmo valor gravado em cada linha de `summary.csv`;
- o tamanho e o SHA-256 de cada CSV de resultados.

O arquivo `.gitattributes` impede a conversão de quebras de linha, para que os hashes continuem válidos depois do *clone*. Não acrescente arquivos `.m` na raiz nem em `matlab/`: o simulador inclui todos eles no agregado das fontes.

## Limites

O modelo representa uma cadeia **genérica**, com tempos em unidades de I. Nenhum parâmetro foi obtido de sistemas reais (STERNA, Link-BR2, GCB, MDLP ou Link 16). O modelo pressupõe:

- um único fluxo de atualizações;
- relógio comum entre as etapas;
- durações fixas;
- uma posição de espera por etapa.

Não há perdas aleatórias, retransmissões nem prioridades. Os resultados não avaliam erro de acompanhamento, desempenho de equipamentos nem eficácia de sistemas de armas. Detalhes estão nos capítulos 3 a 5 do TCC.

## Como citar

SARAIVA, João Augusto Guimarães. **Interoperabilidade entre sistemas de armas em operações conjuntas**: avaliação da atualidade da informação em uma cadeia de enlaces heterogêneos. 2026. Trabalho de Conclusão de Curso (Curso de Aperfeiçoamento Avançado em Sistema de Armas) – Centro de Instrução Almirante Alexandrino, Marinha do Brasil, Rio de Janeiro, 2026.

O arquivo `CITATION.cff` traz os mesmos dados em formato legível pelo GitHub.

## Licença

Distribuído sob a licença MIT. Veja `LICENSE`.
