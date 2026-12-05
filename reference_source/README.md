# Origem dos dados de referência

`Dados_Verificacao_Semana2_v1_0.json` é uma cópia integral da entrega da semana 2, preservada como entrada histórica do gerador. Seu SHA-256 é registrado no histórico do JSON atualizado e no relatório `reference_data_checks.json`.

Execute `python build_reference_data.py` na raiz do pacote para reconstruir `data/Dados_Verificacao_Semana2.json` e `reference_data_checks.json`. O script usa somente bibliotecas padrão do Python e resolve os caminhos em relação ao próprio arquivo, independentemente do diretório corrente.

Os valores de referência não são extraídos de H5 nem do simulador MATLAB. A construção usa:

- Os 108 eventos manuais da semana 2, com preservação integral dos horários e estados anteriores e posteriores de cada política.
- A fórmula de atualizações periódicas sem descarte, com entregas `d_n = nI + D`, para V1, V2 e V4.
- Intervalos de idade e picos especificados manualmente, com aritmética racional exata, para V6, sua variante com encerramento sem evento e V7.
- A extensão manual de C1 até `9,6 I` para as entregas, os estados finais e os balanços de V7.

As quatro alterações textuais das ações de oportunidades de B vazias estão registradas no histórico. Elas não alteram os 108 horários ou estados. O gerador inclui asserções sobre durações, frações do consumidor em V7, balanços finais e preservação dos traços. Esses dados servem como resultados esperados para testar a implementação; a aprovação aritmética do gerador não substitui a execução dos testes MATLAB/Octave.

O bloco `automation` utiliza `schema_version = 1`. Tempos de configuração e registros de entrega estão em ticks inteiros, com `1000 ticks = I`. As métricas normalizadas são frações `{num, den}`. Os limiares da lista `E` seguem a ordem de `cfg.L_tick`. O vetor de estado segue `A_s, A_w, P_s, P_w, B_s, B_w, uC_tick`, com `-1` representando posição vazia ou informação ainda indefinida. Os seis primeiros campos são identificadores de mensagem, começando em zero; o último é o carimbo temporal de geração em ticks.

O gerador é uma conferência das derivações e um formatador dos resultados esperados. Ele não mantém filas nem agenda eventos e, portanto, não reproduz o algoritmo do simulador que está sendo verificado.
