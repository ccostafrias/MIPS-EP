# Entradas para testar o EP

Cada `.txt` contém instruções em binário ASCII, sem comentários. Os casos inválidos contêm defeitos intencionais: não corrija sua formatação.

Use um arquivo por execução. Configure seu caminho no Assembly ou informe-o ao programa, conforme a interface que você implementar. Caminhos relativos dependem do diretório de trabalho do MARS; use o caminho absoluto se houver dúvida. Para testar falha ao abrir, informe um caminho que não existe.

## Ordem de uso

1. `01_leitura`: valide a leitura e a conversão antes de executar instruções.
2. `02_execucao`: confira registradores e memória, inicialmente sem cache.
3. `03_cache`: confira a execução completa com FETCH, LW e SW passando pela cache.
4. `04_erros_execucao`: confira a rejeição controlada de endereços e instruções inválidos.

Todos os resultados funcionais pressupõem memória e registradores inicialmente zerados, PC = 0 e cache inicialmente inválida. Registradores não alterados permanecem zero. `Mem32[e]` significa a palavra de 32 bits que começa no endereço simulado `e`. Valores negativos são representações em complemento de dois. Cada teste válido deve funcionar nas duas organizações; reinicialize todo o estado entre elas.

Os resultados esperados abaixo foram obtidos pela codificação das instruções e análise manual. Os arquivos ainda não foram executados no MARS: não há simulador implementado neste repositório.

Para arquivos sem instruções, o enunciado pede detecção do caso. A recomendação destes testes é emitir uma mensagem clara e encerrar sem executar nem dividir por zero nas estatísticas. Para opcode/funct fora do subconjunto, os testes recomendam rejeição explícita.

## 01_leitura/validos

| Arquivo | O que verifica | Resultado esperado |
|---|---|---|
| [01_uma_instrucao.txt](01_leitura/validos/01_uma_instrucao.txt) | Uma linha com LF | 1 instrução; palavra 0x20010001. |
| [02_lf.txt](01_leitura/validos/02_lf.txt) | Duas linhas com LF | 2 instruções; palavras 0x20010001 e 0x20020002. |
| [03_crlf.txt](01_leitura/validos/03_crlf.txt) | Duas linhas com CRLF | Mesmo resultado de 02_lf.txt. |
| [04_linhas_vazias.txt](01_leitura/validos/04_linhas_vazias.txt) | Linhas vazias antes, entre e depois | 2 instruções; ignorar as linhas vazias. |
| [05_sem_quebra_final.txt](01_leitura/validos/05_sem_quebra_final.txt) | Última linha sem quebra | 2 instruções; processar a última linha no EOF. |
| [06_limite_64.txt](01_leitura/validos/06_limite_64.txt) | Limite permitido | 64 instruções; se executar, R1 = 64. |
| [07_bit_mais_alto.txt](01_leitura/validos/07_bit_mais_alto.txt) | Palavra com bit 31 igual a 1 | 1 instrução; preservar o padrão 0xAC000100. |

## 01_leitura/invalidos

| Arquivo | O que verifica | Resultado esperado |
|---|---|---|
| [01_31_bits.txt](01_leitura/invalidos/01_31_bits.txt) | Linha curta | Rejeitar: linha com 31 bits. |
| [02_33_bits.txt](01_leitura/invalidos/02_33_bits.txt) | Linha longa | Rejeitar: linha com 33 bits. |
| [03_caractere_invalido.txt](01_leitura/invalidos/03_caractere_invalido.txt) | Caractere 2 em linha de tamanho 32 | Rejeitar: caractere diferente de 0 ou 1. |
| [04_espaco.txt](01_leitura/invalidos/04_espaco.txt) | Espaço em linha de tamanho 32 | Rejeitar: uma linha com espaço não é uma linha vazia. |
| [05_65_instrucoes.txt](01_leitura/invalidos/05_65_instrucoes.txt) | Acima do limite | Rejeitar a 65ª instrução; não escrever além do vetor. |
| [06_arquivo_vazio.txt](01_leitura/invalidos/06_arquivo_vazio.txt) | Arquivo de zero bytes | Detectar ausência de instruções e encerrar com mensagem clara. |
| [07_so_linhas_vazias.txt](01_leitura/invalidos/07_so_linhas_vazias.txt) | Arquivo só com quebras de linha | Detectar ausência de instruções após ignorar linhas vazias. |

## 02_execucao

| Arquivo | O que verifica | Resultado esperado |
|---|---|---|
| [01_addi_positivo.txt](02_execucao/01_addi_positivo.txt) | ADDI positivo | R1 = 42. |
| [02_imediato_negativo.txt](02_execucao/02_imediato_negativo.txt) | Extensão de sinal | R1 = -1 (0xFFFFFFFF); R2 = -3 (0xFFFFFFFD). |
| [03_add.txt](02_execucao/03_add.txt) | ADD com dois registradores | R1 = 7; R2 = -3; R3 = 4. |
| [04_r0.txt](02_execucao/04_r0.txt) | Ignorar escrita em R0, inclusive por LW | R0 = 0; R1 = 7; R2 = 1; Mem32[256] = 7. O LW em R0 ainda deve acessar a cache. |
| [05_limites_dados.txt](02_execucao/05_limites_dados.txt) | Primeira e última palavras da região de dados | R1 = R2 = R3 = 42; Mem32[256] = Mem32[1020] = 42. |
| [06_base_imediato_negativo.txt](02_execucao/06_base_imediato_negativo.txt) | Endereço = base + imediato com sinal | R1 = 264; R2 = R3 = 77; Mem32[256] = 77. |
| [07_resultados_32_bits.txt](02_execucao/07_resultados_32_bits.txt) | Resultado de 32 bits sem trap de overflow | R1 = 0x80000000; R2 = 0x7FFFFFFF; R3 = 0. |

### Instruções representadas

- `01_addi_positivo.txt`: ADDI R1,R0,42.
- `02_imediato_negativo.txt`: ADDI R1,R0,-1; ADDI R2,R1,-2.
- `03_add.txt`: ADDI R1,R0,7; ADDI R2,R0,-3; ADD R3,R1,R2.
- `04_r0.txt`: ADDI R0,R0,99; ADDI R1,R0,7; ADD R0,R1,R1; SW R1,256(R0); LW R0,256(R0); ADDI R2,R0,1.
- `05_limites_dados.txt`: ADDI R1,R0,42; SW R1,256(R0); SW R1,1020(R0); LW R2,256(R0); LW R3,1020(R0).
- `06_base_imediato_negativo.txt`: ADDI R1,R0,264; ADDI R2,R0,77; SW R2,-8(R1); LW R3,-8(R1).
- `07_resultados_32_bits.txt`: ADDI R1,R0,1; repetir ADD R1,R1,R1 por 31 vezes; ADDI R2,R1,-1; ADD R3,R1,R1.

## 03_cache

| Arquivo | O que verifica | Resultado esperado |
|---|---|---|
| [01_duas_palavras_mesmo_bloco.txt](03_cache/01_duas_palavras_mesmo_bloco.txt) | Localidade espacial: 256 e 260 estão no mesmo bloco | R3 = R4 = 7; Mem32[256] = Mem32[260] = 7. Em ambas: 10 acessos, 6 HITs e 4 MISSes. Substituições: direto 1; duas vias 0. |
| [02_exemplo_enunciado.txt](03_cache/02_exemplo_enunciado.txt) | Exemplo de conflito do enunciado | R8 = R9 = R10 = 42; Mem32[512] = Mem32[576] = 42. Direto: 9 acessos, 2 HITs, 7 MISSes, 4 substituições. Duas vias: 9 acessos, 4 HITs, 5 MISSes, 1 substituição. |
| [03_lru.txt](03_cache/03_lru.txt) | Três blocos disputam um conjunto; reutilizar 256 antes de inserir 320 | R1 = 256; R2 a R7 = 0. Na cache de duas vias, os seis LW devem produzir MISS, MISS, HIT, MISS, HIT, MISS. No direto: MISS, MISS, HIT, MISS, MISS, HIT. |
| [04_sw_e_recarregamento.txt](03_cache/04_sw_e_recarregamento.txt) | SW em bloco ausente, expulsão e recarregamento | R2 = R5 = 99; R3 = R4 = 0; Mem32[256] = 99. O bloco de 256 deve ser carregado no SW e, após ser expulso, recuperar 99 da memória no último LW. |

### Instruções representadas

- `01_duas_palavras_mesmo_bloco.txt`: ADDI R1,R0,256; ADDI R2,R0,7; SW R2,0(R1); SW R2,4(R1); LW R3,0(R1); LW R4,4(R1).
- `02_exemplo_enunciado.txt`: ADDI R8,R0,42; SW R8,512(R0); SW R8,576(R0); LW R9,512(R0); LW R10,576(R0).
- `03_lru.txt`: ADDI R1,R0,256; LW R2,0(R1); LW R3,32(R1); LW R4,0(R1); LW R5,64(R1); LW R6,0(R1); LW R7,32(R1).
- `04_sw_e_recarregamento.txt`: ADDI R1,R0,256; ADDI R2,R0,99; SW R2,0(R1); LW R3,32(R1); LW R4,64(R1); LW R5,0(R1).

## 04_erros_execucao

| Arquivo | O que verifica | Resultado esperado |
|---|---|---|
| [01_lw_desalinhado.txt](04_erros_execucao/01_lw_desalinhado.txt) | LW desalinhado | Rejeitar endereço 258. |
| [02_sw_desalinhado.txt](04_erros_execucao/02_sw_desalinhado.txt) | SW desalinhado | Rejeitar endereço 258. |
| [03_regiao_codigo.txt](04_erros_execucao/03_regiao_codigo.txt) | Endereço alinhado na região reservada ao código | Rejeitar acesso de dados a 252. |
| [04_endereco_negativo.txt](04_erros_execucao/04_endereco_negativo.txt) | Endereço negativo | Rejeitar endereço -4. |
| [05_fora_memoria.txt](04_erros_execucao/05_fora_memoria.txt) | Endereço após o fim da memória | Rejeitar endereço 1024. |
| [06_opcode_nao_suportado.txt](04_erros_execucao/06_opcode_nao_suportado.txt) | Opcode ORI não implementado | Informar instrução não suportada e interromper a execução de forma controlada. |
| [07_funct_nao_suportado.txt](04_erros_execucao/07_funct_nao_suportado.txt) | Formato R com funct de SUB | Não tratar qualquer opcode zero como ADD; informar instrução não suportada. |
| [08_lw_r0_invalido.txt](04_erros_execucao/08_lw_r0_invalido.txt) | LW com destino R0 e endereço inválido | Rejeitar endereço 258; destino R0 não elimina a validação do acesso. |

### Instruções representadas

- `01_lw_desalinhado.txt`: LW R1,258(R0).
- `02_sw_desalinhado.txt`: SW R0,258(R0).
- `03_regiao_codigo.txt`: LW R1,252(R0).
- `04_endereco_negativo.txt`: LW R1,-4(R0).
- `05_fora_memoria.txt`: SW R0,1024(R0).
- `06_opcode_nao_suportado.txt`: ORI R1,R0,1 — fora do subconjunto do EP.
- `07_funct_nao_suportado.txt`: SUB R1,R0,R0 — fora do subconjunto do EP.
- `08_lw_r0_invalido.txt`: LW R0,258(R0).

## Como interpretar os testes de cache

- Contabilize cada FETCH, LW e SW como um acesso. Trazer duas palavras em um preenchimento de bloco não representa dois novos acessos do processador.
- MISS em linha inválida não conta como substituição de linha válida.
- O SW atualiza a memória principal imediatamente (write-through). Se faltar o bloco, primeiro carrega as duas palavras (write-allocate).
- O FETCH participa da mesma cache e também pode expulsar dados.
- No teste LRU, os endereços 256, 288 e 320 pertencem ao conjunto 0 na cache de duas vias. O FETCH inicial também usa esse conjunto. Contabilize todos esses acessos.

No exemplo do enunciado, a ordem temporal correta dos acessos é:

| Acesso | Tipo | Endereço | Direto | Duas vias |
|---|---|---:|---|---|
| 1 | FETCH | 0 | MISS | MISS |
| 2 | FETCH | 4 | HIT | HIT |
| 3 | SW | 512 | MISS | MISS |
| 4 | FETCH | 8 | MISS | MISS |
| 5 | SW | 576 | MISS | MISS |
| 6 | FETCH | 12 | HIT | HIT |
| 7 | LW | 512 | MISS | HIT |
| 8 | FETCH | 16 | MISS | MISS |
| 9 | LW | 576 | MISS | HIT |

A página 31 do PDF agrupa os FETCH antes dos acessos a dados. Use a ordem temporal acima para comparar o rastreamento; neste exemplo os totais finais coincidem com os do PDF.
