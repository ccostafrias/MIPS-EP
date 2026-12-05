# Simulador de processador MIPS com cache

O MARS 4.5 executa o programa `ep_simulador.asm`. O simulador lê palavras de 32 bits de um arquivo de texto e interpreta ADD, ADDI, LW e SW. Cada entrada válida roda duas vezes com o mesmo estado inicial. A primeira execução usa oito linhas de mapeamento direto. A segunda usa quatro conjuntos de duas vias com LRU. Ambas têm capacidade de 64 bytes e blocos de 8 bytes.

## Executar no MARS

Na raiz do projeto, ajuste o caminho do JAR para sua instalação e execute:

```sh
java -Djava.awt.headless=true -jar /caminho/para/Mars.jar nc ep_simulador.asm
```

Na interface gráfica, abra `ep_simulador.asm`, habilite a opção de instruções estendidas para montar `la` e mantenha **Delayed branching** desmarcado. Use **Run → Assemble** e **Run → Go**. O trace e os relatórios aparecem em **Run I/O**.

O rótulo `arquivo_entrada` no início de `.data` aponta para `programa.txt`. Um caminho relativo parte do **diretório de trabalho do MARS**. Para executar a partir de outra pasta, informe um caminho absoluto no rótulo. Monte novamente após editar o Assembly. Para testar uma entrada diferente, por exemplo:

```asm
arquivo_entrada: .asciiz "tests/03_cache/03_lru.txt"
```

## Entrada e execução

- Cada linha contém 32 caracteres ASCII `0` ou `1`. O leitor aceita LF, CRLF, linhas vazias e a última linha sem quebra. O limite é de 64 instruções e 8191 bytes de arquivo.
- O programa ocupa palavras a partir de 0. LW e SW aceitam endereços de **256 a 1020**, múltiplos de quatro. Um endereço inválido gera diagnóstico com o PC e o endereço efetivo antes de qualquer acesso de dados à cache.
- Cada linha do trace corresponde a um acesso do processador na ordem em que ocorreu. Para cada instrução, o FETCH precede sua execução. No exemplo, o terceiro acesso é o SW em 512. A página 31 do enunciado agrupa as buscas para apresentação.
- Um MISS carrega as duas palavras do bloco. O SW atualiza a cache e a memória principal. Uma substituição conta apenas quando a linha anterior era válida. A leitura de duas palavras durante o preenchimento faz parte de um único acesso.
- Após cada execução, o relatório exibe R0, os demais registradores não nulos e as palavras de dados não nulas. A verificação de coerência compara as duas palavras de cada linha válida com a memória. Um erro de execução produz estatísticas parciais. O segundo modo começa com a imagem original.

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
Cache x memoria: COERENTE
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
Cache x memoria: COERENTE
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

O mapa de memória, as interfaces das rotinas e a convenção de pilha estão no cabeçalho do [Assembly](ep_simulador.asm). Os [casos de teste](tests/README.md) documentam as entradas e os resultados esperados. A [análise comparativa](ANALISE.md) explica os conflitos e as mudanças de geometria da cache.
