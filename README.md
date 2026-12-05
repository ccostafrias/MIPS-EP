# Simulador de processador MIPS com cache

O MARS 4.5 executa o programa `ep_simulador.asm`. O simulador lê palavras de 32 bits de um arquivo de texto e interpreta ADD, ADDI, LW e SW. Cada entrada válida roda duas vezes com o mesmo estado inicial. A primeira execução usa oito linhas de mapeamento direto. A segunda usa quatro conjuntos de duas vias com LRU. Ambas têm capacidade de 64 bytes e blocos de 8 bytes.

[Execução](#executar-no-mars) · [Saída do exemplo](#saída-do-exemplo) · [Mapa de memória](#mapa-de-memória) · [Rotinas e registradores](#rotinas-e-registradores) · [Pilha](#convenção-de-chamada-e-pilha)

## Executar no MARS

Na raiz do projeto, ajuste o caminho do JAR para sua instalação e execute:

```sh
java -Djava.awt.headless=true -jar /caminho/para/Mars.jar nc ep_simulador.asm
```

Na interface gráfica, abra `ep_simulador.asm`, habilite a opção de instruções estendidas para montar `la` e mantenha **Delayed branching** desmarcado. Use **Run → Assemble** e **Run → Go**. O trace e os relatórios aparecem em **Run I/O**.

O rótulo `arquivo_entrada` no início de `.data` contém um caminho absoluto para `programa.txt`. Em outra máquina, ajuste esse caminho ou use apenas `"programa.txt"` e inicie o MARS na raiz do projeto. Caminhos relativos partem do **diretório de trabalho do MARS**. Monte novamente após editar o Assembly.

Para testar a substituição por LRU, use esta entrada.

```asm
arquivo_entrada: .asciiz "inputs/03_cache/03_lru.txt"
```

## Entrada e execução

- Cada linha contém 32 caracteres ASCII `0` ou `1`. O leitor aceita LF, CRLF, linhas vazias e a última linha sem quebra. O limite é de 64 instruções e 8191 bytes de arquivo.
- O programa ocupa palavras a partir de 0. LW e SW aceitam endereços de **256 a 1020**, múltiplos de quatro. Um endereço inválido gera diagnóstico com o PC e o endereço efetivo antes de qualquer acesso de dados à cache.
- Cada linha do trace corresponde a um acesso do processador na ordem em que ocorreu. Para cada instrução, o FETCH precede sua execução. No exemplo, o terceiro acesso é o SW em 512. A página 31 do enunciado agrupa as buscas para apresentação.
- Um MISS carrega as duas palavras do bloco. O SW atualiza a cache e a memória principal. Uma substituição conta apenas quando a linha anterior era válida. A leitura de duas palavras durante o preenchimento faz parte de um único acesso.
- Após cada execução, o relatório exibe R0, os demais registradores não nulos, as palavras de dados não nulas e as estatísticas da cache. A verificação de coerência compara as duas palavras de cada linha válida com a memória e emite o aviso `INCOERENTE` somente se encontrar uma divergência. Um erro de execução produz estatísticas parciais. O segundo modo começa com a imagem original.

## Saída do exemplo

O arquivo fornecido grava 42 nos endereços 512 e 576 e depois lê ambos. A saída abaixo foi obtida no MARS 4.5.

```text
=== Mapeamento direto ===
#01 FETCH end=0 bloco=0 tag=0 idx=0 off=0 MISS subst=NAO
#02 FETCH end=4 bloco=0 tag=0 idx=0 off=4 HIT subst=NAO
#03 SW end=512 bloco=64 tag=8 idx=0 off=0 MISS subst=SIM
#04 FETCH end=8 bloco=1 tag=0 idx=1 off=0 MISS subst=NAO
#05 SW end=576 bloco=72 tag=9 idx=0 off=0 MISS subst=SIM
#06 FETCH end=12 bloco=1 tag=0 idx=1 off=4 HIT subst=NAO
#07 LW end=512 bloco=64 tag=8 idx=0 off=0 MISS subst=SIM
#08 FETCH end=16 bloco=2 tag=0 idx=2 off=0 MISS subst=NAO
#09 LW end=576 bloco=72 tag=9 idx=0 off=0 MISS subst=SIM

Registradores (R0 e valores nao nulos)
R0=0 0x00000000
R8=42 0x0000002a
R9=42 0x0000002a
R10=42 0x0000002a

Memoria de dados (palavras nao nulas)
Mem[512]=42 0x0000002a
Mem[576]=42 0x0000002a

Estatisticas da cache
Grupo	Acessos	HITs	MISSes	HIT %	MISS %	Subst.
GLOBAL	9	2	7	22,22%	77,78%	4
FETCH	5	2	3	40,00%	60,00%	0
LW	2	0	2	0,00%	100,00%	2
SW	2	0	2	0,00%	100,00%	2

=== Two-way ===
#01 FETCH end=0 bloco=0 tag=0 set=0 via=0 off=0 MISS subst=NAO
#02 FETCH end=4 bloco=0 tag=0 set=0 via=0 off=4 HIT subst=NAO
#03 SW end=512 bloco=64 tag=16 set=0 via=1 off=0 MISS subst=NAO
#04 FETCH end=8 bloco=1 tag=0 set=1 via=0 off=0 MISS subst=NAO
#05 SW end=576 bloco=72 tag=18 set=0 via=0 off=0 MISS subst=SIM
#06 FETCH end=12 bloco=1 tag=0 set=1 via=0 off=4 HIT subst=NAO
#07 LW end=512 bloco=64 tag=16 set=0 via=1 off=0 HIT subst=NAO
#08 FETCH end=16 bloco=2 tag=0 set=2 via=0 off=0 MISS subst=NAO
#09 LW end=576 bloco=72 tag=18 set=0 via=0 off=0 HIT subst=NAO

Registradores (R0 e valores nao nulos)
R0=0 0x00000000
R8=42 0x0000002a
R9=42 0x0000002a
R10=42 0x0000002a

Memoria de dados (palavras nao nulas)
Mem[512]=42 0x0000002a
Mem[576]=42 0x0000002a

Estatisticas da cache
Grupo	Acessos	HITs	MISSes	HIT %	MISS %	Subst.
GLOBAL	9	4	5	44,44%	55,56%	1
FETCH	5	2	3	40,00%	60,00%	0
LW	2	2	0	100,00%	0,00%	0
SW	2	0	2	0,00%	100,00%	1

=== Comparativo global ===
Grupo	Acessos	HITs	MISSes	HIT %	MISS %	Subst.
Direto	9	2	7	22,22%	77,78%	4
Two-way	9	4	5	44,44%	55,56%	1
```

[Casos de teste](inputs/README.md) · [Análise comparativa](ANALISE.md)

## Mapa de memória

O simulador guarda o estado da máquina em `.data`. Uma palavra ocupa **4 bytes**. Por exemplo, o valor de R8 fica 32 bytes após o início de `registradores`. Já o endereço simulado 512 fica 512 bytes após o início de `memoria`.

### Entrada e processador

| Rótulo | Declaração | O que guarda |
|---|---|---|
| `arquivo_entrada` | `.asciiz` | Caminho editável, com um byte zero ao final. |
| `buffer_arquivo` | `.space 8192` | Até 8191 bytes de texto e o terminador. |
| `programa` | `.space 256` | Até 64 instruções convertidas em palavras. A diretiva `.align 2` alinha o vetor em 4 bytes. |
| `quantidade` | `.word`, 4 B | Número de instruções válidas. |
| `memoria` | `.space 1024` | Código nos bytes 0–255 e dados nos bytes 256–1023. |
| `registradores` | `.space 128` | As 32 palavras de R0 a R31. |
| `PC_simulado` | `.word`, 4 B | Endereço da próxima instrução. |
| `IR_simulado` | `.word`, 4 B | Instrução obtida no último FETCH. |

### Cache e relatório

| Rótulo | Declaração | O que guarda |
|---|---|---|
| `modo_cache` | `.word`, 4 B | 0 para mapeamento direto e 1 para duas vias. |
| `linhas_cache` | `.space 128` | Oito linhas de 16 B. Cada uma guarda validade, tag e duas palavras. São 64 B de dados e 64 B de metadados. |
| `lru` | `.space 16` | Uma palavra por conjunto, com o número da próxima via a substituir quando ambas estão ocupadas. |
| `evento` | `.space 28` | Endereço, tipo, tag, índice ou conjunto, via, indicador de HIT e indicador de substituição. |
| `contadores` | `.space 64` | Quatro grupos, na ordem GLOBAL, FETCH, LW e SW. Cada grupo guarda acessos, HITs, MISSes e substituições. |
| `totais` | `.space 32` | Os quatro contadores globais de cada execução, usados no comparativo. |
| `fim_estado` | Rótulo, 0 B | Marca o fim da área zerada antes de cada execução, que começa em `memoria`. |
| `nomes` | Quatro `.word`, 16 B | Ponteiros para os nomes dos quatro grupos de contadores. |
| `nome_*`, `titulo_*`, `cabecalho`, `txt_*`, `erro_*` | `.asciiz` | Nomes, títulos, colunas, campos do trace e mensagens de erro. Cada texto ocupa um byte por caractere ASCII mais o terminador. |

## Rotinas e registradores

Os nomes com `$` identificam registradores do MARS usados para implementar o simulador. Os nomes R0–R31 na saída identificam as posições do vetor `registradores`. Nas tabelas, a seta indica que o mesmo registrador passa a guardar outro valor.

### Leitura e execução

| Rotina | Parâmetros e retorno | Uso dos registradores |
|---|---|---|
| `main` | Recebe o status da leitura em `$v0` e passa o modo em `$a0`. | `$t0` aponta para o modo e `$t1` guarda seu valor. |
| `ler_arquivo` | Usa `$a0–$a2` nas operações de arquivo. Devolve 0 em `$v0` em caso de sucesso ou 1 em caso de erro. | `$t0` descritor, `$t1` total de bytes, `$t2` capacidade → teste → byte, `$t3–$t4` cursor e limite, `$t5` linha. |
| `converter_binario` | Recebe o número de bytes em `$a0` e devolve o status em `$v0`. | `$t0–$t1` cursor e fim, `$t2` linha, `$t3` bits lidos, `$t4` palavra acumulada, `$t5` quantidade, `$t6` caractere → bit, `$t7` teste → deslocamento, `$t8` destino. |
| `inicializar_execucao` | Recebe o modo em `$a0`. | `$t0–$t3` guardam destino, limite, palavra e origem durante a cópia. |
| `executar` | Passa endereço, tipo e dado à cache em `$a0–$a2`. Recebe a palavra em `$v0`. | `$t0` ponteiro → IR, `$t1` PC → opcode → funct, `$t2` limite ou teste, `$t3` base de R, `$t4` rs → valor, `$t5` deslocamento de rt ou rd, `$t6` imediato → soma ou endereço, `$t7` valor de rt. |
| `erro_execucao` | Recebe mensagem e detalhe em `$a0–$a1`. | `$t0` detalhe e `$t1` PC da instrução que falhou. |

### Acessos à cache

| Rotina | Parâmetros e retorno | Uso dos registradores |
|---|---|---|
| `acessar_cache` | `$a0` endereço, `$a1` tipo (1 FETCH, 2 LW, 3 SW), `$a2` valor do SW. Devolve a palavra em `$v0`. | `$t0` evento, `$t1` bloco → base, `$t2` índice ou conjunto, `$t3` tag, `$t4` linha candidata → escolhida, `$t5–$t6` validade, ponteiros e dados, `$t7` modo, `$t8` via, `$t9` HIT. |
| `contabilizar` | Lê `evento` e atualiza o total global e o grupo do acesso. | `$t0` evento, `$t1` contadores, `$t2` grupo → deslocamento, `$t3` HIT, `$t4` substituição, `$t5` contador, `$t6` grupos restantes. |
| `verificar_coerencia` | Devolve 1 em `$v0` se os dados coincidirem ou 0 se houver divergência. | `$t0` linha física, `$t1` cursor, `$t2` modo, `$t3` tag → bloco → endereço, `$t4–$t5` palavras da cache e da memória. |

### Impressão

| Rotina | Uso dos registradores |
|---|---|
| `imprimir_trace` | `$t0` aponta para `evento` e `$t1` percorre os campos do acesso. |
| `imprimir_relatorio` | `$s0` identifica o grupo. `$t0–$t3` guardam índice ou endereço, ponteiro, valor e limite. |
| `imprimir_comparativo` | Passa o nome da organização e o endereço dos totais em `$a0–$a1`. |
| `imprimir_linha` | Recebe nome e endereço em `$a0–$a1`. Preserva a base em `$s0` e lê cada contador em `$t0`. |
| `imprimir_porcentagem` | Recebe numerador e total em `$a0–$a1`. Usa `$t0` para escala → quociente, `$t1` para divisor → teste e `$t2` para a fração. A divisão deixa quociente em `LO` e resto em `HI`. |

## Convenção de chamada e pilha

| Registradores | Regra |
|---|---|
| `$a0–$a3` e `$v0` | Os argumentos passam pelos `$a` e o retorno por `$v0`. Nas impressões, `$v0` seleciona o serviço do MARS e `$a0` fornece o valor. |
| `$t0–$t9` | O chamador salva na pilha os temporários de que ainda precisa após `jal`. Por exemplo, `executar` preserva o deslocamento de rt durante o LW. |
| `$s0` e `$ra` | A rotina que usa `$s0` salva e restaura seu valor. As rotinas que fazem chamadas com `jal` também preservam o endereço de retorno em `$ra`. |
| `$sp` | Cada rotina reserva e libera um múltiplo de 4 bytes para manter a pilha alinhada. |
