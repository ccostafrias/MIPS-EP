# Análise das duas caches

## Por que as duas vias aumentaram os HITs?

Os endereços 512 e 576 pertencem aos blocos 64 e 72. No mapeamento direto ambos usam a linha 0, inicialmente ocupada pelo bloco de instruções 0. O primeiro SW substitui esse bloco. O segundo SW substitui o dado recém-gravado. Cada LW posterior volta a expulsar o dado do outro endereço. São quatro MISSes de dados e quatro substituições.

Na cache de duas vias, o primeiro SW ocupa a via livre do conjunto 0. O segundo SW encontra o conjunto cheio e substitui o bloco de instruções 0, usado há mais tempo. Os blocos 64 e 72 passam a coexistir. Os dois LW dão HIT. Como as cinco buscas de instrução produzem dois HITs em ambos os modos, a diferença global vem exatamente dessas duas leituras de dados.

## O que muda com o tamanho do bloco?

Mantendo 64 bytes de capacidade, blocos de 16 bytes trazem quatro palavras por MISS e deixam quatro linhas na cache. O FETCH em 0 já traz as instruções em 4, 8 e 12. Os acessos seguintes a essas palavras podem dar HIT enquanto o bloco continuar residente. Como há menos linhas, outros blocos podem expulsá-lo mais cedo. No exemplo direto, o SW em 512 expulsa o bloco das instruções antes do FETCH em 8. Com blocos de 4 bytes ocorre o inverso: cabem 16 linhas e cada FETCH sequencial precisa trazer sua própria palavra. O efeito depende da ordem dos acessos e dos índices que eles disputam.

## O que muda ao dobrar a capacidade?

Mantendo blocos de 8 bytes, a cache direta de 128 bytes tem 16 linhas. Os blocos 64 e 72 passam a usar as linhas 0 e 8. O primeiro SW ainda expulsa o bloco de instruções 0, mas os dois dados permanecem residentes até os LW. A cache de duas vias passa a ter oito conjuntos. Os blocos 0, 64 e 72 ainda usam o conjunto 0 e o segundo SW ainda expulsa o bloco 0.

| Capacidade e organização | Acessos | HITs | MISSes | Substituições |
|---|---:|---:|---:|---:|
| 64 bytes, direta | 9 | 2 | 7 | 4 |
| 64 bytes, duas vias | 9 | 4 | 5 | 1 |
| 128 bytes, direta (projeção) | 9 | 4 | 5 | 1 |
| 128 bytes, duas vias (projeção) | 9 | 4 | 5 | 1 |
