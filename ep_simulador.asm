# Simulador MIPS32 com cache unificada - MARS 4.5 (delayed branching desligado).
# A unica pseudo-instrucao usada e la, apenas para enderecos de rotulos de .data.
#
# MAPA DA MEMORIA DO HOSPEDEIRO (tamanhos em bytes)
# arquivo_entrada: .asciiz, caminho editavel + 1 byte NUL. buffer_arquivo: .space 8192.
# programa: .space 256, imagem original. quantidade: .word 4, instrucoes carregadas.
# modo_cache: .word 4, 0 direto / 1 duas vias. totais: .space 32, uma linha por modo.
# memoria: .space 1024. registradores: .space 128. PC_simulado e IR_simulado: .word 4 cada.
# linhas_cache: .space 128, 8 registros de 16 (valid, tag, palavra 0, palavra 1).
# lru: .space 16, 4 words com a proxima via vitima. contadores: .space 64,
# 4 linhas (global, FETCH, LW, SW) x 4 words (acessos, hits, misses, substituicoes).
# evento: .space 28, words para endereco, tipo, tag, indice/conjunto, via, hit, substituicao.
# fim_estado marca o fim exclusivo da area zerada. nomes: .word 16, ponteiros para grupos.
# Textos .asciiz, tamanhos em bytes incluindo NUL.
# nome_* (grupos e modos), sufixo e tamanho:
#   global 7, fetch 6, lw 3, sw 3, direto 7, duas 8.
# titulo_* (secoes), sufixo e tamanho:
#   direto 28, duas 18, regs 40, mem 39, comparativo 29.
# cabecalho (47): colunas.
# txt_* (campos do trace, estado e PC), sufixo e tamanho:
#   end 6, bloco 8, tag 6, idx 6, set 6, via 6, off 6, hit 5, miss 6, sim
#   12, nao 12, mem 5, fecha 3, coerente 27, incoerente 29, pc 5.
# erro_* (diagnosticos), sufixo e tamanho:
#   abrir 24, leitura 22, grande 43, vazio 37, bit 35, tamanho 37, limite
#   36, opcode 31, funct 29, codigo 34, fora 33, alinhamento 38.
#
# MAPA DOS REGISTRADORES REAIS (a0/v0 tambem servem de argumento/servico nas impressoes)
# main: t0 modo/base, t1 modo; a0 modo; v0 status da entrada.
# ler_arquivo: t0 descritor, t1 total lido, t2 capacidade/teste/byte, t3 cursor,
#   t4 fim do buffer, t5 linha; a0..a2 argumentos de arquivo; v0 servico/retorno.
# converter_binario: a0 bytes; t0 cursor, t1 fim, t2 linha, t3 bits, t4 acumulador,
#   t5 quantidade, t6 byte/bit, t7 teste/offset, t8 destino. v0 status.
# inicializar_execucao: a0 modo; t0 cursor/base, t1 limite, t2 dado/teste, t3 fonte.
# executar: t0 base/PC/IR, t1 PC/opcode, t2 limite/constante/teste, t3 base de R,
#   t4 rs->valor, t5 rt->offset destino, t6 imediato->soma/endereco, t7 valor de rt;
#   a0 endereco/mensagem, a1 tipo/detalhe, a2 palavra de SW; v0 palavra lida.
# erro_execucao: a0 mensagem, a1 detalhe; t0 detalhe, t1 PC da instrucao.
# acessar_cache: a0 endereco, a1 tipo (1 FETCH, 2 LW, 3 SW), a2 valor de SW;
#   t0 evento, t1 bloco/base, t2 indice/conjunto, t3 tag, t4 primeira linha->escolhida,
#   t5 valid/comparacao/endereco, t6 tag/word/bit, t7 modo, t8 via, t9 hit.
#   v0 palavra acessada. contabilizar: t0 evento, t1 contadores, t2 grupo/offset,
#   t3 hit, t4 substituicao, t5 contador; t6 numero de linhas a atualizar.
# imprimir_trace: t0 evento, t1 campo/ponteiro; a0 argumento, v0 servico.
# verificar_coerencia: t0 linha fisica, t1 cursor, t2 modo, t3 tag->bloco->endereco,
#   t4 indice/word cache, t5 word memoria; v0=1 coerente ou 0 incoerente.
# imprimir_relatorio: s0 grupo, t0 indice/endereco, t1 base/ponteiro, t2 valor,
#   t3 teste/fim da copia; a0 nome, a1 linha de contadores. imprimir_comparativo: a0 nome, a1 linha.
# imprimir_linha: s0 linha, t0 campo; a0 nome/numerador, a1 linha/denominador.
# imprimir_porcentagem: a0 numerador, a1 denominador, t0 escala/quociente,
#   t1 dobro do denominador/divisor 100/teste, t2 fracao; LO/HI quociente/resto.
#
# CONVENCAO: argumentos em a0..a3, retorno em v0. Temporarios pertencem ao chamador.
# Antes de jal, um t ainda necessario vai para a pilha. Cada rotina nao folha
# preserva ra; quem usa s0 o salva e restaura. Quadros multiplos de 4 bytes.
# Syscalls do MARS preservam os registradores fora dos resultados documentados.

.data
arquivo_entrada: .asciiz "/home/wilso/Documentos/GitHub/MIPS-EP/programa.txt"
buffer_arquivo: .space 8192                # Entrada ASCII e terminador
.align 2                                  # Alinha programa em 4 bytes para lw/sw.
programa:       .space 256                 # Imagem original das 64 instrucoes
quantidade:     .word 0                    # Numero de instrucoes
modo_cache:     .word 0                    # 0 direto, 1 two-way
totais:         .space 32                  # Quatro contadores por organizacao

# Intervalo [memoria, fim_estado) reinicializado antes de cada execucao.
memoria:        .space 1024                # 256 palavras alinhadas
registradores:  .space 128                 # R0..R31 simulados
PC_simulado:    .word 0                    # Endereco da proxima instrucao
IR_simulado:    .word 0                    # Ultima instrucao buscada
linhas_cache:   .space 128                 # Oito linhas de quatro words
lru:            .space 16                  # Via a substituir em cada conjunto
contadores:     .space 64                  # Global/FETCH/LW/SW, 16 bytes cada
evento:         .space 28                  # Campos do acesso atual
fim_estado:
nomes: .word nome_global, nome_fetch, nome_lw, nome_sw  # Rotulos dos quatro grupos
nome_global: .asciiz "GLOBAL"
nome_fetch:  .asciiz "FETCH"
nome_lw:     .asciiz "LW"
nome_sw:     .asciiz "SW"
nome_direto: .asciiz "Direto"
nome_duas:   .asciiz "Two-way"
titulo_direto: .asciiz "\n=== Mapeamento direto ===\n"
titulo_duas:   .asciiz "\n=== Two-way ===\n"
titulo_regs:   .asciiz "Registradores (R0 e valores nao nulos)\n"
titulo_mem:    .asciiz "Memoria de dados (palavras nao nulas)\n"
titulo_comparativo: .asciiz "\n=== Comparativo global ===\n"
cabecalho: .asciiz "Grupo\tAcessos\tHITs\tMISSes\tHIT %\tMISS %\tSubst.\n"
txt_end:   .asciiz " end="
txt_bloco: .asciiz " bloco="
txt_tag:   .asciiz " tag="
txt_idx:   .asciiz " idx="
txt_set:   .asciiz " set="
txt_via:   .asciiz " via="
txt_off:   .asciiz " off="
txt_hit:   .asciiz " HIT"
txt_miss:  .asciiz " MISS"
txt_sim:   .asciiz " subst=SIM\n"
txt_nao:   .asciiz " subst=NAO\n"
txt_mem:   .asciiz "Mem["
txt_fecha: .asciiz "]="
txt_coerente: .asciiz "Cache x memoria: COERENTE\n"
txt_incoerente: .asciiz "Cache x memoria: INCOERENTE\n"
erro_abrir: .asciiz "Erro ao abrir arquivo: "
erro_leitura: .asciiz "Erro ao ler arquivo: "
erro_grande: .asciiz "Erro: arquivo atingiu 8192 bytes na linha "
erro_vazio: .asciiz "Erro: arquivo sem instrucoes, linha "
erro_bit: .asciiz "Erro: caractere invalido na linha "
erro_tamanho: .asciiz "Erro: linha deve ter 32 bits, linha "
erro_limite: .asciiz "Erro: mais de 64 instrucoes, linha "
erro_opcode: .asciiz "Erro: opcode invalido, opcode="
erro_funct: .asciiz "Erro: funct invalido, funct="
erro_codigo: .asciiz "Erro: regiao de codigo, endereco="
erro_fora: .asciiz "Erro: fora da memoria, endereco="
erro_alinhamento: .asciiz "Erro: endereco desalinhado, endereco="
txt_pc: .asciiz " PC="

.text
.globl main

# --- main() -> encerra pelo servico 10. Salva ra. ---
main:
    addiu $sp, $sp, -4                       # reserva retorno
    sw $ra, 0($sp)                           # preserva chamador
    jal ler_arquivo                          # valida e prepara a imagem original
    bne $v0, $zero, encerrar_programa        # diagnostico de entrada ja impresso
    addu $a0, $zero, $zero                   # modo direto

rodar_organizacao:
    jal inicializar_execucao                 # limpa o estado e recopia o programa
    jal executar                             # ciclo ate o fim ou primeiro erro
    jal imprimir_relatorio                   # inclui estado parcial em caso de erro
    la $t0, modo_cache                       # consulta o modo concluido
    lw $t1, 0($t0)                           # t1 = modo
    addiu $a0, $zero, 1                      # proximo modo = two-way
    beq $t1, $zero, rodar_organizacao        # executa a segunda organizacao
    jal imprimir_comparativo                 # totais das duas execucoes

encerrar_programa:
    lw $ra, 0($sp)                           # recupera retorno
    addiu $sp, $sp, 4                        # libera quadro
    addiu $v0, $zero, 10                     # encerra o MARS
    syscall                                  # fim ordenado

# --- ler_arquivo() -> v0=0 sucesso, 1 erro. Folha com salto final ao conversor. ---
ler_arquivo:
    la $a0, arquivo_entrada                  # nome editavel
    addu $a1, $zero, $zero                   # flags de leitura
    addu $a2, $zero, $zero                   # modo ignorado
    addiu $v0, $zero, 13                     # abrir
    syscall                                  # v0 = descritor ou erro
    slt $t2, $v0, $zero                      # falha ao abrir?
    bne $t2, $zero, falha_ao_abrir           # descritor invalido
    addu $t0, $v0, $zero                     # preserva descritor
    addu $t1, $zero, $zero                   # total de bytes

ler_proximo_trecho:
    addu $a0, $t0, $zero                     # descritor
    la $a1, buffer_arquivo                   # base da entrada
    addu $a1, $a1, $t1                       # primeira posicao livre
    addiu $t2, $zero, 8192                   # capacidade
    subu $a2, $t2, $t1                       # bytes disponiveis
    addiu $v0, $zero, 14                     # ler
    syscall                                  # v0 = quantidade, zero em EOF
    slt $t2, $v0, $zero                      # erro de leitura?
    bne $t2, $zero, falha_ao_ler             # fecha antes de informar
    beq $v0, $zero, fechar_entrada           # EOF confirmado
    addu $t1, $t1, $v0                       # acumula bytes lidos
    sltiu $t2, $t1, 8192                     # ainda ha espaco?
    bne $t2, $zero, ler_proximo_trecho       # aceita leituras parciais

fechar_entrada:
    addu $a0, $t0, $zero                     # descritor valido
    addiu $v0, $zero, 16                     # fechar
    syscall                                  # libera o arquivo
    la $t3, buffer_arquivo                   # inicio para conversao ou diagnostico
    addu $t4, $t3, $t1                       # fim exclusivo
    sltiu $t2, $t1, 8192                     # cabe o terminador?
    beq $t2, $zero, localizar_linha_limite   # nao escreve alem do buffer
    sb $zero, 0($t4)                         # terminador adicional, EOF usa contagem
    addu $a0, $t1, $zero                     # bytes efetivos
    j converter_binario                      # retorno direto ao chamador original

localizar_linha_limite:
    addiu $t5, $zero, 1                      # primeira linha fisica
    addiu $t4, $t4, -1                       # endereco do byte 8192
contar_quebras_antes_limite:
    beq $t3, $t4, informar_buffer_cheio      # linha contendo o byte limite
    lbu $t2, 0($t3)                          # byte do prefixo
    addiu $t2, $t2, -10                      # zero se LF
    addiu $t3, $t3, 1                        # avanca cursor
    bne $t2, $zero, contar_quebras_antes_limite# continua a mesma linha
    addiu $t5, $t5, 1                        # proxima linha
    j contar_quebras_antes_limite            # continua contagem

informar_buffer_cheio:
    la $a0, erro_grande                      # mensagem de capacidade
    addu $t2, $t5, $zero                     # linha do limite
    j informar_erro_linha                    # usa saida comum

falha_ao_ler:
    addu $a0, $t0, $zero                     # descritor aberto
    addiu $v0, $zero, 16                     # fechar
    syscall                                  # libera mesmo com erro
    la $a0, erro_leitura                     # causa da falha
    j informar_erro_arquivo                  # imprime caminho

falha_ao_abrir:
    la $a0, erro_abrir                       # causa da falha
informar_erro_arquivo:
    addiu $v0, $zero, 4                      # imprime mensagem selecionada
    syscall                                  # escreve o diagnostico
    la $a0, arquivo_entrada                  # caminho que falhou
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 10                     # fim da linha
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $v0, $zero, 1                      # retorna falha
    jr $ra                                   # volta a main

# --- converter_binario(a0=bytes) -> v0=0 sucesso, 1 erro. Folha, sem pilha. ---
converter_binario:
    la $t0, buffer_arquivo                   # cursor
    addu $t1, $t0, $a0                       # fim exclusivo distingue NUL interno de EOF
    addiu $t2, $zero, 1                      # linha fisica
    addu $t5, $zero, $zero                   # quantidade de instrucoes

iniciar_linha:
    addu $t3, $zero, $zero                   # quantidade de bits na linha
    addu $t4, $zero, $zero                   # acumulador da palavra
ler_bit_ou_quebra:
    beq $t0, $t1, finalizar_linha            # EOF tambem fecha a ultima linha
    lbu $t6, 0($t0)                          # proximo caractere
    addiu $t7, $zero, 10                     # LF
    beq $t6, $t7, finalizar_linha            # deixa cursor no LF
    addiu $t7, $zero, 13                     # CR
    beq $t6, $t7, validar_crlf               # exige LF depois do CR
    addiu $t6, $t6, -48                      # t6 reutilizado como bit
    sltiu $t7, $t6, 2                        # aceita apenas 0 ou 1
    beq $t7, $zero, linha_caractere_invalido # inclui NUL interno
    sltiu $t7, $t3, 32                       # espaco para mais um bit?
    beq $t7, $zero, linha_tamanho_invalido   # 33o bit
    sll $t4, $t4, 1                          # abre posicao para bit
    or $t4, $t4, $t6                         # incorpora bit menos significativo
    addiu $t3, $t3, 1                        # conta bit
    addiu $t0, $t0, 1                        # proximo byte
    j ler_bit_ou_quebra                      # continua linha

validar_crlf:
    addiu $t0, $t0, 1                        # byte imediatamente apos CR
    beq $t0, $t1, linha_caractere_invalido   # CR isolado no EOF
    lbu $t6, 0($t0)                          # deve ser LF
    addiu $t7, $zero, 10                     # LF
    bne $t6, $t7, linha_caractere_invalido   # CR isolado no meio

finalizar_linha:
    beq $t3, $zero, avancar_linha            # ignora linha vazia
    addiu $t7, $zero, 32                     # largura obrigatoria
    bne $t3, $t7, linha_tamanho_invalido     # linha curta
    sltiu $t7, $t5, 64                       # ha espaco no programa?
    beq $t7, $zero, linha_excede_programa    # rejeita a 65a
    sll $t7, $t5, 2                          # t7 reutilizado como offset
    la $t8, programa                         # imagem original
    addu $t8, $t8, $t7                       # endereco da instrucao
    sw $t4, 0($t8)                           # guarda os 32 bits
    addiu $t5, $t5, 1                        # mais uma instrucao

avancar_linha:
    beq $t0, $t1, terminar_conversao         # EOF processado
    addiu $t0, $t0, 1                        # consome o LF
    addiu $t2, $t2, 1                        # incrementa linha inclusive se vazia
    j iniciar_linha                          # zera o acumulador

terminar_conversao:
    beq $t5, $zero, entrada_sem_instrucoes   # nenhuma palavra valida
    la $t8, quantidade                       # tamanho efetivo do programa
    sw $t5, 0($t8)                           # publica quantidade validada
    addu $v0, $zero, $zero                   # sucesso
    jr $ra                                   # volta a main

entrada_sem_instrucoes:
    la $a0, erro_vazio                       # linha em que chegou ao EOF
    j informar_erro_linha                    # imprime causa e linha
linha_excede_programa:
    la $a0, erro_limite                      # excesso de instrucoes
    j informar_erro_linha                    # imprime causa e linha
linha_caractere_invalido:
    la $a0, erro_bit                         # caractere fora do alfabeto
    j informar_erro_linha                    # imprime causa e linha
linha_tamanho_invalido:
    la $a0, erro_tamanho                     # largura errada
informar_erro_linha:
    addiu $v0, $zero, 4                      # a0 contem mensagem
    syscall                                  # imprime a causa
    addu $a0, $t2, $zero                     # numero da linha fisica
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 10                     # fim da linha
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $v0, $zero, 1                      # retorna falha
    jr $ra                                   # volta a main

# --- inicializar_execucao(a0=modo). Folha, sem pilha. ---
inicializar_execucao:
    la $t0, modo_cache                       # seleciona organizacao
    sw $a0, 0($t0)                           # preserva modo fora da area zerada
    la $t0, memoria                          # primeiro byte do estado
    la $t1, fim_estado                       # fim exclusivo
zerar_estado:
    sw $zero, 0($t0)                         # zera uma word
    addiu $t0, $t0, 4                        # proxima word
    bne $t0, $t1, zerar_estado               # inclui cache, LRU e contadores

    la $t0, memoria                          # destino
    la $t3, programa                         # fonte original
    la $t1, quantidade                       # quantidade de instrucoes
    lw $t1, 0($t1)                           # words a copiar
    sll $t1, $t1, 2                          # bytes a copiar
    addu $t1, $t0, $t1                       # limite exclusivo de destino
copiar_programa:
    lw $t2, 0($t3)                           # word original
    sw $t2, 0($t0)                           # carregamento inicial fora da cache
    addiu $t3, $t3, 4                        # proxima fonte
    addiu $t0, $t0, 4                        # proximo destino
    bne $t0, $t1, copiar_programa            # quantidade e positiva
    beq $a0, $zero, anunciar_direto          # titulo do modo
    la $a0, titulo_duas                      # titulo do trace
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    jr $ra                                   # retorna
anunciar_direto:
    la $a0, titulo_direto                    # titulo do trace
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    jr $ra                                   # retorna

# --- executar(). Salva ra e, durante LW, o offset de rt. ---
executar:
    addiu $sp, $sp, -8                       # ra e temporario do chamador
    sw $ra, 4($sp)                           # preserva retorno
ciclo_fde:
    la $t0, PC_simulado                      # base do PC
    lw $t1, 0($t0)                           # endereco da proxima busca
    la $t2, quantidade                       # tamanho do programa
    lw $t2, 0($t2)                           # numero de instrucoes
    sll $t2, $t2, 2                          # fim exclusivo em bytes
    beq $t1, $t2, fim_ciclo_fde              # todas as instrucoes executadas
    addu $a0, $t1, $zero                     # endereco do FETCH
    addiu $a1, $zero, 1                      # tipo FETCH
    jal acessar_cache                        # v0 = instrucao lida
    la $t0, IR_simulado                      # base do IR
    sw $v0, 0($t0)                           # IR recebe a instrucao
    la $t0, PC_simulado                      # incrementa o PC apos busca
    lw $t1, 0($t0)                           # PC da instrucao buscada
    addiu $t1, $t1, 4                        # proximo PC
    sw $t1, 0($t0)                           # publica PC atualizado

    addu $t0, $v0, $zero                     # t0 reutilizado como IR
    srl $t1, $t0, 26                         # opcode
    la $t3, registradores                    # base de R
    srl $t4, $t0, 21                         # campo rs
    andi $t4, $t4, 31                        # indice rs
    sll $t4, $t4, 2                          # offset de rs
    addu $t4, $t3, $t4                       # endereco de R[rs]
    lw $t4, 0($t4)                           # t4 reutilizado como operando rs
    srl $t5, $t0, 16                         # campo rt
    andi $t5, $t5, 31                        # indice rt
    sll $t5, $t5, 2                          # offset de rt
    addu $t7, $t3, $t5                       # endereco de R[rt]
    lw $t7, 0($t7)                           # valor de R[rt]
    beq $t1, $zero, executar_formato_r       # opcode zero usa funct

    sll $t6, $t0, 16                         # descarta metade superior
    sra $t6, $t6, 16                         # imediato com extensao de sinal
    addu $t6, $t4, $t6                       # soma de ADDI ou endereco efetivo
    addiu $t2, $zero, 8                      # opcode ADDI
    beq $t1, $t2, gravar_registrador         # resultado pronto
    addiu $t2, $zero, 35                     # opcode LW
    beq $t1, $t2, validar_endereco_dados     # leitura
    addiu $t2, $zero, 43                     # opcode SW
    beq $t1, $t2, validar_endereco_dados     # escrita
    la $a0, erro_opcode                      # diagnostico
    addu $a1, $t1, $zero                     # opcode desconhecido
    j relatar_falha_execucao                 # preserva estatisticas parciais

executar_formato_r:
    andi $t1, $t0, 63                        # funct
    addiu $t2, $zero, 32                     # funct ADD
    bne $t1, $t2, funcao_desconhecida        # rejeita outras operacoes R
    srl $t5, $t0, 11                         # t5 reutilizado para rd
    andi $t5, $t5, 31                        # indice rd
    sll $t5, $t5, 2                          # offset do destino rd
    addu $t6, $t4, $t7                       # soma modulo 2^32
gravar_registrador:
    beq $t5, $zero, ciclo_fde                # R0 ignora escrita
    addu $t3, $t3, $t5                       # destino rd ou rt
    sw $t6, 0($t3)                           # registra resultado
    j ciclo_fde                              # busca seguinte

validar_endereco_dados:
    sltiu $t2, $t6, 1024                     # unsigned tambem exclui negativos
    beq $t2, $zero, endereco_fora_memoria    # fora de 0..1023
    sltiu $t2, $t6, 256                      # 0..255 reservados para codigo
    bne $t2, $zero, endereco_em_codigo       # LW e SW rejeitados antes da cache
    andi $t2, $t6, 3                         # dois bits de alinhamento
    bne $t2, $zero, endereco_desalinhado     # deve ser multiplo de 4
    addu $a0, $t6, $zero                     # endereco validado
    addiu $t2, $zero, 43                     # distingue SW
    beq $t1, $t2, executar_sw                # escrita sem destino em R

    sw $t5, 0($sp)                           # preserva offset de rt durante o LW
    addiu $a1, $zero, 2                      # tipo LW, mesmo com destino R0
    jal acessar_cache                        # v0 = dado lido
    lw $t5, 0($sp)                           # recupera offset de rt
    la $t3, registradores                    # reconstroi base de R
    addu $t6, $v0, $zero                     # resultado para rt
    j gravar_registrador                     # aplica protecao a R0

executar_sw:
    addiu $a1, $zero, 3                      # tipo SW
    addu $a2, $t7, $zero                     # valor de R[rt]
    jal acessar_cache                        # write-through + write-allocate
    j ciclo_fde                              # instrucao seguinte

funcao_desconhecida:
    la $a0, erro_funct                       # formato R nao suportado
    addu $a1, $t1, $zero                     # funct invalido
    j relatar_falha_execucao                 # informa PC e detalhe
endereco_fora_memoria:
    la $a0, erro_fora                        # endereco invalido
    j informar_endereco                      # usa endereco calculado
endereco_em_codigo:
    la $a0, erro_codigo                      # acesso de dados na regiao de codigo
    j informar_endereco                      # usa endereco calculado
endereco_desalinhado:
    la $a0, erro_alinhamento                 # endereco de word desalinhado
informar_endereco:
    addu $a1, $t6, $zero                     # endereco efetivo com sinal
relatar_falha_execucao:
    jal erro_execucao                        # imprime diagnostico antes do relatorio
fim_ciclo_fde:
    lw $ra, 4($sp)                           # restaura retorno
    addiu $sp, $sp, 8                        # libera quadro
    jr $ra                                   # volta a main

# --- erro_execucao(a0=mensagem, a1=detalhe). Folha, sem pilha. ---
erro_execucao:
    addu $t0, $a1, $zero                     # detalhe numerico
    addiu $v0, $zero, 4                      # mensagem selecionada
    syscall                                  # imprime causa
    addu $a0, $t0, $zero                     # detalhe do erro
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, txt_pc                           # rotulo do PC
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $t1, PC_simulado                      # proximo PC
    lw $t1, 0($t1)                           # valor atualizado pelo FETCH
    addiu $t1, $t1, -4                       # PC da instrucao que falhou
    addu $a0, $t1, $zero                     # PC da falha
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 10                     # fim da linha
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    jr $ra                                   # retorna ao fim do ciclo

# --- acessar_cache(a0=endereco validado, a1=tipo, a2=dado se SW) -> v0=word.
# Salva ra e a palavra de retorno na pilha durante a contabilizacao e o trace. ---
acessar_cache:
    addiu $sp, $sp, -8                       # reserva retorno e resultado
    sw $ra, 4($sp)                           # preserva retorno
    la $t0, evento                           # registro do acesso atual
    sw $a0, 0($t0)                           # endereco
    sw $a1, 4($t0)                           # tipo
    sw $zero, 24($t0)                        # sem substituicao por padrao
    srl $t1, $a0, 3                          # numero do bloco
    la $t7, modo_cache                       # organizacao
    lw $t7, 0($t7)                           # 0 direto, 1 duas vias
    addu $t8, $zero, $zero                   # via inicial 0
    addu $t9, $zero, $zero                   # miss ate encontrar tag valida
    bne $t7, $zero, mapear_conjunto          # duas vias
    andi $t2, $t1, 7                         # indice direto
    srl $t3, $a0, 6                          # tag direta
    sll $t4, $t2, 4                          # 16 bytes por linha
    j localizar_primeira_linha               # base da linha direta

mapear_conjunto:
    andi $t2, $t1, 3                         # conjunto
    srl $t3, $a0, 5                          # tag two-way
    sll $t4, $t2, 5                          # 32 bytes por par de vias

localizar_primeira_linha:
    sw $t2, 12($t0)                          # indice ou conjunto
    sw $t3, 8($t0)                           # tag procurada
    la $t5, linhas_cache                     # base das linhas
    addu $t4, $t5, $t4                       # primeira linha candidata
    lw $t5, 0($t4)                           # validade da primeira linha
    beq $t5, $zero, preencher_linha          # via 1 so e ocupada depois da 0
    lw $t6, 4($t4)                           # tag da primeira linha
    beq $t6, $t3, registrar_hit              # linha ja contem o bloco
    beq $t7, $zero, preencher_linha          # miss direto, vitima unica

    addiu $t8, $zero, 1                      # tentar via 1
    addiu $t4, $t4, 16                       # endereco da segunda via
    lw $t5, 0($t4)                           # validade da via 1
    beq $t5, $zero, preencher_linha          # prioriza segunda via livre
    lw $t6, 4($t4)                           # tag da segunda via
    beq $t6, $t3, registrar_hit              # hit na via 1

    sll $t5, $t2, 2                          # offset de LRU do conjunto
    la $t6, lru                              # base dos bits LRU
    addu $t6, $t6, $t5                       # endereco do bit LRU
    lw $t8, 0($t6)                           # via menos recente
    bne $t8, $zero, preencher_linha          # via 1 ja selecionada
    addiu $t4, $t4, -16                      # seleciona a via 0

preencher_linha:
    lw $t5, 0($t4)                           # validade anterior da vitima
    sw $t5, 24($t0)                          # substituicao somente se ja era valida
    addiu $t5, $zero, 1                      # estado valido
    sw $t5, 0($t4)                           # ativa a linha
    sw $t3, 4($t4)                           # grava nova tag
    sll $t1, $t1, 3                          # endereco alinhado do bloco
    la $t5, memoria                          # base da memoria principal
    addu $t5, $t5, $t1                       # origem das duas words
    lw $t6, 0($t5)                           # palavra 0
    sw $t6, 8($t4)                           # palavra 0 na cache
    lw $t6, 4($t5)                           # palavra 1
    sw $t6, 12($t4)                          # palavra 1 na cache
    j atualizar_lru                          # miss concluido

registrar_hit:
    addiu $t9, $zero, 1                      # hit, sem substituicao
atualizar_lru:
    sw $t8, 16($t0)                          # via acessada
    sw $t9, 20($t0)                          # hit ou miss
    beq $t7, $zero, acessar_word_da_linha    # direto dispensa LRU
    sll $t5, $t2, 2                          # offset do conjunto
    la $t6, lru                              # base de LRU
    addu $t5, $t6, $t5                       # endereco de lru[set]
    xori $t6, $t8, 1                         # vitima futura = outra via
    sw $t6, 0($t5)                           # atualiza em hit ou preenchimento

acessar_word_da_linha:
    andi $t5, $a0, 4                         # offset da palavra: 0 ou 4
    addu $t4, $t4, $t5                       # soma deslocamento dentro dos dados
    addiu $t5, $zero, 3                      # tipo SW
    bne $a1, $t5, ler_word_da_linha          # FETCH ou LW
    sw $a2, 8($t4)                           # atualiza a word na cache
    la $t5, memoria                          # base da memoria principal
    addu $t5, $t5, $a0                       # endereco exato da word
    sw $a2, 0($t5)                           # write-through
ler_word_da_linha:
    lw $t6, 8($t4)                           # word final do acesso
    sw $t6, 0($sp)                           # preserva valor nas chamadas
    jal contabilizar                         # incrementa global e tipo
    jal imprimir_trace                       # mostra o acesso no instante em que ocorreu
    lw $v0, 0($sp)                           # resultado do acesso
    lw $ra, 4($sp)                           # restaura retorno
    addiu $sp, $sp, 8                        # libera quadro
    jr $ra                                   # retorna ao ciclo

# --- contabilizar(). Folha. Consome evento e incrementa duas linhas. ---
contabilizar:
    la $t0, evento                           # registro do acesso
    la $t1, contadores                       # primeira linha = global
    lw $t2, 4($t0)                           # tipo
    sll $t2, $t2, 4                          # offset da linha especifica
    lw $t3, 20($t0)                          # hit (0 ou 1)
    lw $t4, 24($t0)                          # substituicao (0 ou 1)
    addiu $t6, $zero, 2                      # duas linhas para atualizar
somar_evento:
    lw $t5, 0($t1)                           # acessos
    addiu $t5, $t5, 1                        # mais um acesso
    sw $t5, 0($t1)                           # publica total
    lw $t5, 4($t1)                           # hits
    addu $t5, $t5, $t3                       # soma indicador de hit
    sw $t5, 4($t1)                           # publica hits
    lw $t5, 8($t1)                           # misses
    addiu $t5, $t5, 1                        # miss = 1 - hit
    subu $t5, $t5, $t3                       # cancela incremento em hit
    sw $t5, 8($t1)                           # publica misses
    lw $t5, 12($t1)                          # substituicoes
    addu $t5, $t5, $t4                       # soma indicador
    sw $t5, 12($t1)                          # publica substituicoes
    addu $t1, $t1, $t2                       # seleciona linha do tipo
    addiu $t6, $t6, -1                       # uma linha concluida
    bne $t6, $zero, somar_evento             # faz a linha especifica
    jr $ra                                   # retorna

# --- imprimir_trace(). Folha. Evento atual e total global ja contabilizado. ---
imprimir_trace:
    la $t0, evento                           # registro atual
    addiu $a0, $zero, 35                     # inicio do numero sequencial
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $t1, contadores                       # total global = sequencia do acesso
    lw $t1, 0($t1)                           # numero sequencial
    sltiu $t1, $t1, 10                       # precisa de zero a esquerda?
    beq $t1, $zero, escrever_sequencia       # ja tem dois ou mais digitos
    addiu $a0, $zero, 48                     # zero a esquerda
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
escrever_sequencia:
    la $t1, contadores                       # recupera numero
    lw $t1, 0($t1)                           # acessos totais
    addu $a0, $t1, $zero                     # sequencia
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 32                     # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 4($t0)                           # tipo do acesso
    sll $t1, $t1, 2                          # offset na tabela de nomes
    la $a0, nomes                            # base da tabela
    addu $a0, $a0, $t1                       # endereco do ponteiro
    lw $a0, 0($a0)                           # nome do tipo
    addiu $v0, $zero, 4                      # impressao de string
    syscall                                  # imprime FETCH, LW ou SW
    la $a0, txt_end                          # rotulo do endereco
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 0($t0)                           # endereco
    addu $a0, $t1, $zero                     # endereco simulado
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, txt_bloco                        # rotulo do bloco
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    srl $t1, $t1, 3                          # bloco do endereco
    addu $a0, $t1, $zero                     # numero do bloco
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, txt_tag                          # rotulo da tag
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 8($t0)                           # tag
    addu $a0, $t1, $zero                     # tag em decimal
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $t1, modo_cache                       # modo atual
    lw $t1, 0($t1)                           # 0 direto, 1 duas vias
    bne $t1, $zero, escrever_conjunto_via    # associativa
    la $a0, txt_idx                          # rotulo do indice
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 12($t0)                          # indice
    addu $a0, $t1, $zero                     # indice da linha
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    j escrever_offset                        # campos comuns

escrever_conjunto_via:
    la $a0, txt_set                          # rotulo do conjunto
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 12($t0)                          # conjunto
    addu $a0, $t1, $zero                     # numero do conjunto
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, txt_via                          # rotulo da via
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 16($t0)                          # via acessada
    addu $a0, $t1, $zero                     # numero da via
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
escrever_offset:
    la $a0, txt_off                          # rotulo do deslocamento
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 0($t0)                           # endereco completo
    andi $t1, $t1, 7                         # offset em bytes
    addu $a0, $t1, $zero                     # deslocamento
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t1, 20($t0)                          # indicador de hit
    la $a0, txt_hit                          # mensagem para hit
    bne $t1, $zero, escrever_resultado_busca # se hit, usa essa mensagem
    la $a0, txt_miss                         # mensagem para miss
escrever_resultado_busca:
    addiu $v0, $zero, 4                      # imprime resultado
    syscall                                  # HIT ou MISS
    lw $t1, 24($t0)                          # indicador de substituicao
    la $a0, txt_sim                          # houve substituicao
    bne $t1, $zero, escrever_substituicao    # se houve, usa SIM
    la $a0, txt_nao                          # sem substituicao
escrever_substituicao:
    addiu $v0, $zero, 4                      # imprime indicador e quebra
    syscall                                  # fim do trace
    jr $ra                                   # retorna

# --- verificar_coerencia() -> v0=1 coerente, 0 incoerente. Folha. ---
verificar_coerencia:
    addu $t0, $zero, $zero                   # indice fisico
    la $t1, linhas_cache                     # cursor da linha
    la $t2, modo_cache                       # organizacao atual
    lw $t2, 0($t2)                           # 0 direto, 1 duas vias
conferir_linha:
    lw $t4, 0($t1)                           # validade
    beq $t4, $zero, avancar_conferencia      # so compara linhas validas
    lw $t3, 4($t1)                           # tag armazenada
    bne $t2, $zero, reconstruir_bloco_associativo# recompoe conforme modo
    sll $t3, $t3, 3                          # tag seguida de tres bits de indice
    or $t3, $t3, $t0                         # bloco = tag*8 + indice
    j comparar_duas_words                    # endereco da origem
reconstruir_bloco_associativo:
    sll $t3, $t3, 2                          # tag seguida de dois bits de conjunto
    srl $t4, $t0, 1                          # conjunto = linha fisica / 2
    or $t3, $t3, $t4                         # bloco = tag*4 + conjunto
comparar_duas_words:
    sll $t3, $t3, 3                          # t3 reutilizado como endereco em bytes
    la $t4, memoria                          # base real
    addu $t3, $t4, $t3                       # ponteiro da word 0 na memoria
    lw $t4, 8($t1)                           # word 0 na cache
    lw $t5, 0($t3)                           # word 0 na memoria
    bne $t4, $t5, detectar_incoerencia       # primeira divergencia
    lw $t4, 12($t1)                          # word 1 na cache
    lw $t5, 4($t3)                           # word 1 na memoria
    bne $t4, $t5, detectar_incoerencia       # segunda divergencia
avancar_conferencia:
    addiu $t0, $t0, 1                        # indice fisico seguinte
    addiu $t1, $t1, 16                       # linha seguinte
    sltiu $t4, $t0, 8                        # faltam linhas?
    bne $t4, $zero, conferir_linha           # continua varredura
    addiu $v0, $zero, 1                      # todos os pares iguais
    jr $ra                                   # retorna sucesso
detectar_incoerencia:
    addu $v0, $zero, $zero                   # existe divergencia
    jr $ra                                   # retorna falha

# --- imprimir_relatorio(). Salva s0 (grupo) e ra. Copia total para o comparativo. ---
imprimir_relatorio:
    addiu $sp, $sp, -8                       # quadro
    sw $ra, 4($sp)                           # preserva retorno
    sw $s0, 0($sp)                           # preserva registrador salvo
    la $a0, titulo_regs                      # secao dos registradores
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $t0, $zero, $zero                   # primeiro indice
    la $t1, registradores                    # cursor de R
listar_registrador:
    lw $t2, 0($t1)                           # valor de R[indice]
    beq $t0, $zero, escrever_registrador     # mostra sempre R0
    beq $t2, $zero, avancar_registrador      # omite outros zeros
escrever_registrador:
    addiu $a0, $zero, 82                     # letra R
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $a0, $t0, $zero                     # indice simulado
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 61                     # igual
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $a0, $t2, $zero                     # valor com sinal
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 32                     # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $a0, $t2, $zero                     # padrao hexadecimal
    addiu $v0, $zero, 34                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 10                     # fim da linha
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
avancar_registrador:
    addiu $t0, $t0, 1                        # proximo indice
    addiu $t1, $t1, 4                        # proxima word
    sltiu $t3, $t0, 32                       # faltam registradores?
    bne $t3, $zero, listar_registrador       # continua listagem

    la $a0, titulo_mem                       # secao de dados
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $t0, $zero, 256                    # primeiro endereco de dados
    la $t1, memoria                          # base da memoria
    addu $t1, $t1, $t0                       # primeira word de dados
listar_word:
    lw $t2, 0($t1)                           # valor da word
    beq $t2, $zero, avancar_word             # omite words nulas
    la $a0, txt_mem                          # abre indice da memoria
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $a0, $t0, $zero                     # endereco em bytes
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, txt_fecha                        # fecha indice
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $a0, $t2, $zero                     # valor com sinal
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 32                     # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $a0, $t2, $zero                     # padrao hexadecimal
    addiu $v0, $zero, 34                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 10                     # fim da linha
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
avancar_word:
    addiu $t0, $t0, 4                        # endereco simulado seguinte
    addiu $t1, $t1, 4                        # word real seguinte
    sltiu $t3, $t0, 1024                     # ainda na memoria?
    bne $t3, $zero, listar_word              # continua listagem

    jal verificar_coerencia                  # compara as duas words de cada linha valida
    la $a0, txt_coerente                     # mensagem de sucesso
    bne $v0, $zero, escrever_coerencia       # todas iguais
    la $a0, txt_incoerente                   # ha divergencia
escrever_coerencia:
    addiu $v0, $zero, 4                      # imprime mensagem selecionada
    syscall                                  # estado da cache
    la $a0, cabecalho                        # cabecalho de estatisticas
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addu $s0, $zero, $zero                   # grupo global e depois tipos
listar_estatisticas:
    sll $t0, $s0, 2                          # offset do nome
    la $t1, nomes                            # tabela de nomes de grupo
    addu $t1, $t1, $t0                       # posicao do nome
    lw $a0, 0($t1)                           # nome do grupo
    sll $t0, $s0, 4                          # offset dos quatro contadores
    la $a1, contadores                       # base de estatisticas
    addu $a1, $a1, $t0                       # linha do grupo
    jal imprimir_linha                       # imprime contadores e taxas
    addiu $s0, $s0, 1                        # proximo grupo
    sltiu $t3, $s0, 4                        # quatro grupos ao todo
    bne $t3, $zero, listar_estatisticas      # continua tabela

    la $t0, modo_cache                       # modo atual
    lw $t0, 0($t0)                           # numero da organizacao
    sll $t0, $t0, 4                          # offset da linha de totais
    la $t1, totais                           # tabela permanente
    addu $t1, $t1, $t0                       # destino da copia
    la $t0, contadores                       # primeira linha = global
    addiu $t3, $t0, 16                       # fim exclusivo da linha
guardar_total_global:
    lw $t2, 0($t0)                           # contador global
    sw $t2, 0($t1)                           # preserva para a comparacao
    addiu $t0, $t0, 4                        # proximo contador
    addiu $t1, $t1, 4                        # proximo destino
    bne $t0, $t3, guardar_total_global       # copia as quatro words
    lw $s0, 0($sp)                           # restaura grupo do chamador
    lw $ra, 4($sp)                           # restaura retorno
    addiu $sp, $sp, 8                        # libera quadro
    jr $ra                                   # retorna

# --- imprimir_comparativo(). Salva ra. Cada linha representa uma organizacao. ---
imprimir_comparativo:
    addiu $sp, $sp, -4                       # quadro
    sw $ra, 0($sp)                           # preserva retorno
    la $a0, titulo_comparativo               # abre comparativo
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, cabecalho                        # nomes das colunas
    addiu $v0, $zero, 4                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    la $a0, nome_direto                      # organizacao direta
    la $a1, totais                           # primeira linha
    jal imprimir_linha                       # totais diretos
    la $a0, nome_duas                        # organizacao two-way
    la $a1, totais                           # base da tabela
    addiu $a1, $a1, 16                       # segunda linha
    jal imprimir_linha                       # totais two-way
    lw $ra, 0($sp)                           # restaura retorno
    addiu $sp, $sp, 4                        # libera quadro
    jr $ra                                   # retorna

# --- imprimir_linha(a0=nome, a1=endereco dos quatro contadores). Salva s0, ra. ---
imprimir_linha:
    addiu $sp, $sp, -8                       # quadro
    sw $ra, 4($sp)                           # preserva retorno
    sw $s0, 0($sp)                           # preserva registrador salvo
    addu $s0, $a1, $zero                     # base sobrevive ao calculo das taxas
    addiu $v0, $zero, 4                      # nome da linha
    syscall                                  # imprime grupo ou organizacao
    addiu $a0, $zero, 9                      # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t0, 0($s0)                           # acessos
    addu $a0, $t0, $zero                     # acessos
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 9                      # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t0, 4($s0)                           # hits
    addu $a0, $t0, $zero                     # hits
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 9                      # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t0, 8($s0)                           # misses
    addu $a0, $t0, $zero                     # misses
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 9                      # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $a0, 4($s0)                           # numerador = hits
    lw $a1, 0($s0)                           # denominador = acessos
    jal imprimir_porcentagem                 # taxa de hit
    addiu $a0, $zero, 9                      # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $a0, 8($s0)                           # numerador = misses
    lw $a1, 0($s0)                           # denominador = acessos
    jal imprimir_porcentagem                 # taxa de miss
    addiu $a0, $zero, 9                      # separador
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $t0, 12($s0)                          # substituicoes
    addu $a0, $t0, $zero                     # substituicoes validas
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 10                     # fim da linha
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    lw $s0, 0($sp)                           # restaura registrador salvo
    lw $ra, 4($sp)                           # restaura retorno
    addiu $sp, $sp, 8                        # libera quadro
    jr $ra                                   # retorna

# --- imprimir_porcentagem(a0=n, a1=total). Folha. Arredonda para centesimos. ---
imprimir_porcentagem:
    addu $t0, $zero, $zero                   # 0,00 se total zero
    beq $a1, $zero, separar_centesimos       # evita divisao por zero
    addiu $t0, $zero, 20000                  # fator de escala para arredondar
    multu $a0, $t0                           # ate 128 acessos, produto cabe em word
    mflo $t0                                 # numerador escalado
    addu $t0, $t0, $a1                       # soma meia unidade do denominador
    sll $t1, $a1, 1                          # dobro do total
    div $t0, $t1                             # quociente arredondado
    mflo $t0                                 # centesimos de porcentagem
separar_centesimos:
    addiu $t1, $zero, 100                    # divisor decimal
    div $t0, $t1                             # separa parte inteira e fracao
    mflo $t0                                 # inteira
    mfhi $t2                                 # fracao entre 0 e 99
    addu $a0, $t0, $zero                     # parte inteira
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 44                     # virgula decimal
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    sltiu $t1, $t2, 10                       # falta zero a esquerda?
    beq $t1, $zero, escrever_fracao          # fracao ja tem dois digitos
    addiu $a0, $zero, 48                     # zero a esquerda
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
escrever_fracao:
    addu $a0, $t2, $zero                     # fracao
    addiu $v0, $zero, 1                      # servico de impressao
    syscall                                  # escreve na saida do MARS
    addiu $a0, $zero, 37                     # sinal de porcentagem
    addiu $v0, $zero, 11                     # servico de impressao
    syscall                                  # escreve na saida do MARS
    jr $ra                                   # retorna
