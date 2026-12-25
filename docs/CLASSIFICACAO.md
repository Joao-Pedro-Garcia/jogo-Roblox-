# Classificação etária: o que o jogo mostra e como declarar

**Quem define a idade é a Roblox**, pelo questionário que você responde ao publicar. Eu não posso garantir o resultado.

## O que as mortes mostram
- O corpo vira **casca oca, como louça**: braços e pernas são arrancados, voam, caem e ficam no chão. O amigo vê.
- **Nunca** há sangue, osso, órgão, carne ou ferida. A ponta é um vão preto com borda de gesso. A cabeça nunca é arrancada.
- Cada jogador pode ligar **Ajustes > Cenas mais leves**: o corpo só some.

## Por que não há gore com sangue
Pela documentação oficial da Roblox (Content ratings):
- desmembramento, osso e órgão à mostra **contam como gore** e precisam ser declarados;
- **gore realista e extremo é proibido** em qualquer idade;
- muito sangue realista só para **maiores de 18 com idade verificada**;
- a faixa mais livre (*Minimal*) aceita só violência leve ocasional. Medo leve já é *Mild*, e medo moderado é *Moderate*.

Um jogo de terror, então, dificilmente fica na faixa mais livre, mesmo sem nenhuma morte. **O alvo realista é *Mild* ou *Moderate*.**

| Faixa | Quem alcança, pela documentação |
|---|---|
| *Minimal* ou *Mild* | contas de 5 a 8 anos (Kids) e de 9 a 15 (Select), além de 16+ |
| *Moderate* | 9 a 15 (Select) e 16+; **não** chega aos de 5 a 8 |

Para as contas de menores há ainda requisitos extras de publicação, numa página da Roblox que não consegui abrir daqui
(create.roblox.com/docs/production/publishing/kids-and-select). Leia antes de publicar.

## Como responder ao questionário (com a verdade)
| Pergunta | Resposta honesta |
|---|---|
| Violência | Sim, sem realismo, repetida |
| Sangue | Não |
| Gore | **Declare** o desmembramento e descreva: "corpo oco de louça, sem sangue, osso ou órgão" |
| Medo | Sim: monstros, tensão constante, sustos |

Omitir isso pode tirar o jogo do ar.

## Se a faixa sair mais alta do que você quer
Em `src/shared/Config/Balance.luau`, troque `Dismantle = true` por `false`. As seis mortes voltam à versão leve para todos, sem quebrar nada. Depois refaça o questionário.
