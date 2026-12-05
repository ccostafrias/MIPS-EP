# PAPEL E OBJETIVO

Você é um engenheiro sênior especialista em Assembly MIPS32 e no simulador MARS 4.5. Escreva, do zero, UM programa completo em Assembly MIPS (`.asm`, compatível com o MARS) que é um **simulador de processador MIPS com cache**: um "MARS dentro do MARS".

O MARS executa o meu programa. Meu programa lê um arquivo texto com instruções MIPS codificadas em binário (ASCII '0'/'1'), carrega essas instruções numa **memória principal simulada** (um vetor em `.data`), e as interpreta com um ciclo Fetch-Decode-Execute, tendo registradores simulados (um vetor de 32 words em `.data`) e uma **cache simulada** (arrays em `.data`). Toda leitura de memória (busca de instrução e LW) e toda escrita (SW) passa pela cache. No fim, o programa compara cache de mapeamento direto vs. cache two-way set associative.

**Restrição fundamental:** toda a lógica deve estar em Assembly MIPS. Nada de C, Python etc. no entregável. (Você PODE usar um script Python só como oráculo de teste, fora do entregável, para conferir os resultados esperados.)

Se o PDF `EP2_Final.pdf` estiver disponível, ele é a fonte de verdade; em caso de conflito com este prompt, o PDF vence, com uma exceção: no slide 28 o imediato do ADDI aparece como `0000000000000101` por erro de digitação; o correto é 42 = `0000000000101010` (a instrução é `0x2008002A`).

---

# 1. RESTRIÇÕES DE INSTRUÇÕES (OBRIGATÓRIO)

- **Proibido usar pseudo-instruções.** Nada de: `blt, bgt, ble, bge, bltu, bgtu, move, li, not, neg, abs, sgt, sge, seq, sne, mul` de 3 operandos, `div` de 3 operandos, `rem`, `lw/sw rotulo` (sem registrador base), `b`, etc.
- Única exceção tolerada: `la` para carregar o endereço de um rótulo do `.data` (comente isso no topo do arquivo). Para constantes, use `addi $t, $zero, K`, `ori`, `lui`+`ori`. Depois de `la`, acesse a memória com `lw/sw 0($reg)`.
- Desvios: use apenas `beq`, `bne`, `j`, `jal`, `jr`. Para comparações, combine `slt/slti/sltu/sltiu` com `beq/bne`.
- Multiplicação e divisão por potências de 2: **sempre** com `sll/srl/sra`. Máscaras com `andi`. Offsets de arrays de words: `sll $t, $idx, 2`.
- Aritmética sem trap: `addu/addiu/subu`. Para `div`, use o formato de 2 operandos `div $rs,$rt` + `mflo/mfhi` (só quando shift não resolver, ex.: porcentagem).
- Leitura de bytes: `lb/lbu`. Estenda o imediato com sinal por `sll 16` + `sra 16`.
- Syscalls do MARS: 4 (string), 1 (int), 11 (char), 34 (hex), 10 (exit), 13 (abrir arquivo), 14 (ler arquivo), 16 (fechar arquivo).
- Strings e comentários **só em ASCII** (sem acentos), para não quebrar o MARS.

---

# 2. ESTILO DE CÓDIGO (OBRIGATÓRIO)

- Código **bem espaçado e legível**: linha em branco entre blocos lógicos e banners de comentário por seção/rotina (cabeçalho com nome, parâmetros, retorno e registradores salvos).
- **Labels descritivos**, em snake_case e em português, que dizem o que o desvio faz. Exemplos: `loop_converte_32_bits`, `linha_invalida_tamanho`, `cache_hit`, `cache_miss_preenche_bloco`, `escolhe_via_lru`, `fim_ciclo_fde`, `erro_endereco_desalinhado`. Nada de `L1`, `L2`.
- **Comentário curto à direita de cada linha relevante**, dizendo o que o registrador/variável guarda naquele ponto. Exemplos: `# t0 = numero de bytes lidos`, `# t1 = indice da linha da cache`. Seja sucinto, mas sempre claro.
- Organização: `.data` no topo (com comentário por variável), depois `main`, depois as rotinas em ordem lógica. Fluxo de desvios simples e fácil de seguir.

---

# 3. CONVENÇÃO DE REGISTRADORES E PILHA (OBRIGATÓRIO)

- `$a0-$a3`: **somente parâmetros** de função (e os argumentos exigidos pelas syscalls). Se faltarem registradores para parâmetros, passe os excedentes pela pilha.
- `$v0/$v1`: valores de retorno.
- **Caller-saved:** antes de um `jal`, o chamador salva na pilha os `$t` que ainda precisa e os restaura ao voltar.
- **Callee-saved:** dentro da função, se usar `$s`, salve no prólogo e restaure no epílogo. Funções que chamam outras (não-folha) também salvam/restauram `$ra`. Mantenha `$sp` alinhado em 4.
- **Reaproveite ao máximo os `$t`:** quando um valor deixa de ser necessário, sobrescreva o registrador (e comente a reutilização, ex.: `# t2 reutilizado: agora = tag`). Registradores são poucos; evite `$s` quando um `$t` resolver.
- O estado global do simulador (PC, IR, contadores, modo da cache) fica em `.data`, não em registradores.

---

# 4. MÁQUINA SIMULADA

| Item | Valor |
|---|---|
| Palavra | 32 bits |
| Memória principal simulada | 1024 bytes, endereçamento por byte, acessos por word alinhada (múltiplo de 4) |
| Programa | no máximo 64 instruções, nos endereços 0, 4, 8, ..., 252 |
| Dados | endereços de dados de 256 a 1020 (múltiplos de 4) |
| Registradores | R0..R31 (vetor de 32 words em memória); **R0 sempre 0, escrita em R0 é ignorada** |
| PC inicial | 0; IR inicial 0 |
| ISA | só ADD, ADDI, LW, SW |

Os registradores reais do MARS ($t, $s...) não correspondem a R0..R31 simulados. Para ler/escrever o registrador simulado `n`: `endereco = base_regs + (n << 2)`.

Codificação (MIPS padrão):
- Formato R (ADD): `opcode(6)=000000 | rs(5) | rt(5) | rd(5) | shamt(5) | funct(6)=100000`. Operação: `R[rd] = R[rs] + R[rt]`.
- Formato I: `opcode(6) | rs(5) | rt(5) | imm(16)`.
  - ADDI = `001000`: `R[rt] = R[rs] + signext(imm)`.
  - LW = `100011`: `R[rt] = Mem32[R[rs] + signext(imm)]`.
  - SW = `101011`: `Mem32[R[rs] + signext(imm)] = R[rt]`.
- Extração: `opcode = (IR >> 26) & 0x3F`, `rs = (IR >> 21) & 0x1F`, `rt = (IR >> 16) & 0x1F`, `rd = (IR >> 11) & 0x1F`, `funct = IR & 0x3F`, `imm = IR & 0xFFFF` (depois sign-extend).
- Opcode/funct desconhecido: erro tratado (item 9), nunca crash.

---

# 5. ARQUIVO DE ENTRADA

- O caminho do `.txt` fica **hard-coded numa variável no `.data`** (ex.: `arquivo_entrada: .asciiz "programa.txt"`), com comentário dizendo onde editar.
- Cada linha: exatamente 32 caracteres '0'/'1'. Aceitar LF e CRLF; ignorar linhas vazias; aceitar arquivo com ou sem quebra de linha final.
- Rejeitar: caractere diferente de '0'/'1'; linha com mais ou menos de 32 bits; arquivo vazio (ou só com linhas vazias); mais de 64 instruções; arquivo que preenche o buffer inteiro (grande demais). Informar o número da linha com problema.
- Fluxo: syscall 13 (abrir, flags=0) -> syscall 14 (ler tudo para `buffer_arquivo`, 8192 bytes, terminar com byte 0) -> syscall 16 (fechar) -> percorrer os caracteres, validar cada linha -> converter para word -> guardar no vetor temporário `programa` (64 words).
- Conversão por acúmulo: `valor = (valor << 1) | (caractere - 48)`, 32 vezes. Preservar o padrão de bits mesmo se o bit 31 for 1.
- Falha ao abrir o arquivo (`$v0 < 0`): mensagem clara e fim ordenado do programa.

---

# 6. CICLO FETCH-DECODE-EXECUTE

1. **Fetch:** ler a word em `PC` **via cache** (nunca direto do vetor de memória); colocar em `IR`.
2. `PC = PC + 4`.
3. **Decode:** extrair os campos.
4. **Execute:** ADD/ADDI mexem só nos registradores simulados; LW/SW fazem acesso de dados **via cache**.
5. Repetir enquanto `PC < 4 * numero_de_instrucoes`.

Endereço efetivo: `R[rs] + signext(imm)` em 32 bits. Validar com `sltiu`: `endereco >= 1024` (inclui negativos) é fora da memória, e `endereco & 3 != 0` é desalinhado. Isso evita `bgt`.

---

# 7. CACHE

Unificada (instruções + dados). 64 bytes no total, blocos de 8 bytes (2 words), então 8 blocos. Endereço de 10 bits. Número do bloco = `endereco >> 3`. Offset = `endereco & 7`; palavra dentro do bloco = `(endereco >> 2) & 1`.

**Mapeamento direto:** 8 linhas. `TAG(4) | INDEX(3) | OFFSET(3)`. `index = bloco & 7`, `tag = endereco >> 6`.

**Two-way set associative:** 4 conjuntos x 2 vias. `TAG(5) | SET(2) | OFFSET(3)`. `set = bloco & 3`, `tag = endereco >> 5`. Um bit LRU por conjunto = via a substituir na próxima vez.
- Em MISS: se houver via inválida, usar a via 0 primeiro e depois a 1 (sem contar substituição). Se as duas forem válidas, substituir a via LRU (conta como substituição).
- A cada acesso (HIT ou preenchimento) à via `w` do conjunto, `lru[set] = 1 - w`.

Cada linha guarda: valid, tag, data0, data1. Os arrays podem ser reutilizados nas duas execuções, desde que totalmente reinicializados. Sugestão de layout (flexível, documente o que escolher): `valid`, `tags`, `dados0`, `dados1`, `lru`. No two-way, a posição da linha pode ser `set*2 + via`.

**Leitura (Fetch e LW):** calcular bloco/índice/tag/offset -> procurar linha válida com tag igual -> HIT: devolver a word; MISS: trazer o bloco inteiro (2 words) da memória simulada, atualizar tag/valid/LRU, devolver a word.

**Escrita (SW): write-through + write-allocate.** HIT: atualiza a word na cache. MISS: carrega o bloco primeiro (escolhendo linha/via, contando substituição se for o caso) e depois atualiza a word na cache. Em ambos os casos, escreve o mesmo valor na memória principal simulada. Atualiza LRU e estatísticas.

O mesmo mecanismo de leitura é usado por Fetch e LW, mas as estatísticas são separadas por tipo (FETCH, LW, SW). O carregamento inicial do programa na memória NÃO passa pela cache e NÃO conta como acesso.

---

# 8. DUAS EXECUÇÕES INDEPENDENTES

O mesmo arquivo é executado 2 vezes: 1ª com cache de mapeamento direto, 2ª com two-way. Antes de cada execução: zerar os 32 registradores simulados; PC=0 e IR=0; zerar toda a memória simulada e **recopiar o programa** para ela; invalidar todas as linhas da cache; zerar contadores e bits LRU. Guardar os resultados de cada execução para a comparação final.

---

# 9. TRATAMENTO DE ERROS (o simulador NUNCA pode encerrar de forma inesperada)

Detectar e informar com mensagem clara (tipo do erro, linha do arquivo ou PC/endereço envolvido): arquivo inexistente, arquivo vazio, caractere inválido, linha com tamanho errado, programa com mais de 64 instruções, opcode/funct inválido, endereço de dados desalinhado, endereço fora de 0..1023. Erros de entrada encerram o programa de forma ordenada. Erros de execução (endereço/instrução inválida) interrompem aquela execução, mostram as estatísticas parciais e o programa segue de forma ordenada. Não trate acesso a dados entre 0 e 255 como erro (apenas comente a suposição no código).

---

# 10. RASTREAMENTO E ESTATÍSTICAS

Para cada acesso, imprimir uma linha de trace com: número sequencial; tipo (FETCH/LW/SW); PC (FETCH) ou endereço efetivo (LW/SW); número do bloco; TAG; INDEX/SET (e a via, no two-way); OFFSET; HIT ou MISS; se houve substituição de linha válida. Exemplo:

```
#01 FETCH end=0   bloco=0  tag=0 idx=0 off=0 MISS subst=NAO
#02 FETCH end=4   bloco=0  tag=0 idx=0 off=4 HIT  subst=NAO
```

Ao final de cada execução, imprimir: estado final dos registradores (R0..R31, pelo menos os diferentes de zero, em decimal e hex), as words de dados não nulas da memória (endereços 256..1020), uma **verificação de coerência cache x memória** (cada linha válida da cache deve bater com a memória; imprimir COERENTE/INCOERENTE), e as estatísticas: acessos, HITs, MISSes, taxa de HIT %, taxa de MISS %, substituições de linha válida. Tudo isso **global e separado por FETCH, LW e SW**.

Porcentagens com 2 casas decimais e vírgula, via inteiros e com **arredondamento** (não truncar): `x = (hits*10000*2 + acessos) / (2*acessos)`; parte inteira = `x / 100`, fração = `x % 100` (com zero à esquerda). Proteger divisão por zero (0 acessos -> imprimir 0,00 ou "n/a"). Conferência: 7/9 deve dar 77,78 e 5/9 deve dar 55,56.

Ao final das duas execuções, imprimir uma **tabela comparativa** (Direto x Two-way) com acessos, HITs, MISSes, taxas e substituições.

---

# 11. TESTE DE ACEITAÇÃO (o resultado precisa bater exatamente)

Programa: `ADDI R8,R0,42` / `SW R8,512(R0)` / `SW R8,576(R0)` / `LW R9,512(R0)` / `LW R10,576(R0)`. Arquivo `programa.txt`:

```
00100000000010000000000000101010
10101100000010000000001000000000
10101100000010000000001001000000
10001100000010010000001000000000
10001100000010100000001001000000
```

Esperado: R8=R9=R10=42 e Mem[512]=Mem[576]=42. Sequência de acessos e resultados:

| # | Tipo | End | Bloco | Direto | Two-way |
|---|---|---|---|---|---|
| 1 | FETCH | 0 | 0 | MISS | MISS |
| 2 | FETCH | 4 | 0 | HIT | HIT |
| 3 | FETCH | 8 | 1 | MISS | MISS |
| 4 | FETCH | 12 | 1 | HIT | HIT |
| 5 | FETCH | 16 | 2 | MISS | MISS |
| 6 | SW | 512 | 64 | MISS | MISS |
| 7 | SW | 576 | 72 | MISS | MISS |
| 8 | LW | 512 | 64 | MISS | HIT |
| 9 | LW | 576 | 72 | MISS | HIT |

Totais esperados: **Direto** = 9 acessos, 2 HITs, 7 MISSes, 22,22% / 77,78%, **4** substituições. **Two-way** = 9 acessos, 4 HITs, 5 MISSes, 44,44% / 55,56%, **1** substituição. FETCH: 2 HITs e 3 MISSes nas duas. Dados: direto = 4 MISSes; two-way = 2 HITs e 2 MISSes.

---

# 12. OUTROS ARQUIVOS DE TESTE (crie em `tests/`, com o comportamento esperado documentado)

Linha com menos de 32 bits; linha com mais de 32 bits; caractere inválido; arquivo vazio; imediato positivo e negativo (ADDI com -1, LW/SW com offset negativo); escrita em R0 (ADDI R0,R0,5, R0 deve continuar 0); acessos repetidos ao mesmo bloco; conflito entre blocos de mesmo índice; substituição LRU no two-way (3 blocos distintos no mesmo conjunto, com reacesso ao primeiro antes do terceiro para validar o LRU); endereço desalinhado; endereço fora da memória; ADD com resultado negativo/overflow (usar `addu`); coerência cache x memória após SW; arquivo com CRLF; arquivo sem quebra de linha final.

---

# 13. ROTINAS SUGERIDAS (pode ajustar, mas documente)

`main`, `abrir_arquivo`, `ler_arquivo`, `converter_binario`, `carregar_memoria`, `inicializar_execucao`, `buscar_cache` (ou `ler_palavra` / `escrever_palavra`), `decodificar`, `executar`, `verificar_coerencia`, `imprimir_trace`, `imprimir_relatorio`, `imprimir_porcentagem`, `imprimir_comparativo`, `tratar_erro`. Defina claramente a interface de cada uma (ex.: `ler_palavra($a0=endereco, $a1=tipo) -> $v0=palavra, $v1=status`).

---

# 14. RESUMO FINAL OBRIGATÓRIO

Entregue o mapa de uso em DOIS lugares: (a) como bloco de comentário no topo do `.asm` e (b) na sua resposta final. Ele deve conter:
1. **Variáveis/arrays do `.data`:** nome, tipo (`.word/.space/.asciiz`), tamanho e para que servem (buffer_arquivo, programa, memoria, registradores, PC_simulado, IR_simulado, arrays da cache, contadores, strings).
2. **Registradores do MARS por rotina:** o que cada `$t`, `$s`, `$a`, `$v` guarda em cada rotina e onde há reaproveitamento de `$t`.
3. **Convenção de chamada** adotada e a política de pilha (o que é salvo por quem).

---

# 15. FORMA DE TRABALHO E ENTREGÁVEIS

- Escreva o código em etapas internas (leitura do arquivo -> memória/PC/IR -> decode/execute -> cache direta -> two-way+LRU -> relatório), mas entregue um único `.asm` final coerente.
- Se houver Java e o jar do MARS disponíveis no ambiente, rode em modo headless (`java -jar Mars.jar nc ep.asm`) e confira a saída com o teste de aceitação. Se não, valide com um oráculo em Python (fora do entregável) e diga claramente o que foi e o que não foi executado de verdade.
- Entregue: `ep_simulador.asm`; `programa.txt` (exemplo do item 11); `tests/`; `README.md` com instruções para rodar no MARS (incluindo o aviso de que o caminho do `.txt` é relativo ao diretório de trabalho do MARS ou deve ser absoluto) e saída do exemplo; e `ANALISE.md` curto respondendo: por que a two-way obteve mais HITs? O que acontece se o tamanho do bloco mudar? E se a capacidade da cache dobrar?

# 16. CHECKLIST ANTES DE ENTREGAR

[ ] Nenhuma pseudo-instrução além de `la` (conferir `blt/bgt/ble/bge/move/li/mul/div 3 op`).
[ ] Fetch e LW passam pela cache; SW é write-through + write-allocate.
[ ] R0 nunca é alterado.
[ ] Estado totalmente reinicializado entre as duas execuções.
[ ] Valores do item 11 batem exatamente (inclusive 77,78% e 55,56%).
[ ] Todo erro listado é tratado sem crash.
[ ] Cada linha relevante tem comentário à direita; labels claros; blocos espaçados.
[ ] Convenção de registradores/pilha respeitada; `$t` reaproveitados.
[ ] Resumo de registradores/variáveis no topo do arquivo e na resposta.