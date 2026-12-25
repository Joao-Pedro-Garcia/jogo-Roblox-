# Relatório honesto — 25/12

**Nota geral: 6,7 de 10** (era 6,5). O jogo está completo e joga do começo ao fim no simulador. Ele **nunca foi aberto no Roblox Studio**: neste ambiente
não há Studio. Tudo que depende do motor de verdade (física, aparência final da luz, som, celular, seis pessoas reais) está marcado como não testado.

## A. Estado do projeto
- `NaoSaiaComAsMaosVazias.rbxl`: 248 scripts, cerca de 70 mil linhas (parte são dados de malha), mais uma prévia do mapa para ver no modo de edição.
- Ciclo inteiro: base → descida → mapa gerado → investigação e tarefas → criaturas → captura e resgate → extração → resultados → progressão.

## B e C. Sistemas e provas
Situação: **TS** = implementado e testado no simulador · **NT** = implementado, não testado no motor real · **P** = parcial.

| Sistema | Situação | Evidência |
|---|---|---|
| Geração de mapas | TS | 363 sementes seguidas sem travar (média 0,3 s, pior 1,1 s); em 120 mapas, 30.076 pontos e nenhum fora de alcance; as salas vazias eram todas de saída e foram mobiliadas (restam algumas dos trilhos) |
| Variedade | TS | 40 mapas por instalação: 13 a 24 combinações de tarefas, 6 culpadas, 36 tipos de sala. 3 a 5 combinações de saída e, em 70% das partidas de quem já jogou, uma ocorrência do dia (6 regras) |
| Seis criaturas, IA | TS | 16 de 16 cenários: percebe, captura, é evitada pela defesa certa, solta quem é resgatado, mata quem não é |
| Capturas e mortes | TS (lógica e sequência) / NT (sensação) | 12 de 12 com clientes simulados, mais 6 de 6 mortes em casca oca e 3 criaturas conferidas quadro a quadro pelos olhos do amigo; imagens conferidas |
| Tarefas (6) | TS | 12 de 12, com 1 e com 3 pessoas |
| Equipamentos (21) | TS básico | 21 de 21 vão à mão e reagem ao uso (em alguns, a reação é só um aviso); eficácia contra criatura provada só em crachá, flash e ruído |
| Extração (4 tipos) | TS | partidas completas nas 3 instalações; regra do formulário provada |
| Partida com 6 | TS com robôs / NT com pessoas | 3 de 3; ritmo de 11 a 13 min com robôs distraídos; robôs muito atentos ainda saem em 5 min |
| Quedas, trapaça | TS | 5 de 5 de caos; teleporte para sala trancada desfeito |
| Salvamento | TS com DataStore simulado | 25 de 25, incluindo queda de servidor, dado corrompido e disputa entre servidores |
| Telas (PC e celular) | TS (abrem, sem erro) / NT (toque real) | 21 imagens por aparelho conferidas |
| Iluminação, modelos, animação | NT | vistos em imagens do Blender com as peças do jogo; no Roblox a luz será diferente |
| Som | P | 180 sons criados; **nenhum enviado**. Hoje toca um plano B com poucos clipes embutidos |
| Malha das criaturas | NT | depende de ligar *Allow Mesh / Image APIs*; sem isso aparecem em versão simples |

Nenhum teste vermelho no fechamento. Os das salas agora imitam o jogo: a sala ruim é refeita com outra semente (até 8 vezes), e só conta como falha se nenhuma servir.

## D. Problemas
**Crítico independente:** um segundo avaliador, sem participar da construção, leu o código e apontou 20 defeitos.
Corrigidos: 18, um deles em parte (quem chega muito tarde ainda espera). Descartado com a documentação oficial: 1 (cores da malha). Depende de você: 1 (envio do som).

**Segundo crítico independente** (outro avaliador, também sem participar): 15 achados, vários reproduzidos por ele. Corrigidos: 14.
Em aberto por ser escolha sua: 1 (manter ligadas as mortes em que o corpo se parte; ver `CLASSIFICACAO.md`).
Os piores: o morto reaparecia inteiro por 1 s ao lado dos próprios pedaços; o rosto ficava flutuando sem cabeça; a seta de resgate apontava
para onde a maca já não estava; a chamada nominal punia quem obedecia. As correções têm teste; **ninguém de fora conferiu de novo depois delas**.

Os mais sérios, já corrigidos:
- uma pessoa ausente do teclado impedia o servidor inteiro de jogar;
- o Plantonista agarrava sem aviso; olhar para o chão não funcionava contra o Observado;
- jogando sozinho, os resgates não existiam (agora a pessoa se debate);
- de dentro do armário não se via nada;
- na base, todos nasceriam enterrados até a cintura; a chave da ambulância se multiplicava a cada 5 s;
- o medidor de frequência nunca mostraria número.

**Limitações conhecidas:** roupa em camadas some do corpo no instante em que ele se parte; quem chega depois de 9 min espera na base; o mapa ainda tem 12 mil peças: em qualidade baixa a mobília desenhada caiu
cerca de 80% na média, mas a memória e os quadros por segundo num celular real não foram medidos; as animações são por código, sem captura de movimento.

## Notas (15 categorias)
| Categoria | Nota | Por quê |
|---|---|---|
| Identidade | 8,5 | premissa, normas, telas e textos próprios e coerentes; nenhum jogador opinou ainda |
| Visual | 6,5 | imagens boas para peças nativas; não visto no Roblox; materiais simples |
| Ambientes | 7 | 36 tipos de sala com história; nunca vistos na luz do Roblox |
| Procedural | 8 | alcance e variedade medidos |
| Criaturas | 7 | Surdina 7,5 · Plantonista 7,5 · Observado 7 · Arquivista 7 · Acompanhante 7,5 · Inquilino 7. Seis lógicas distintas; som próprio ainda mudo |
| IA | 7 | defesas e resgates provados; pessoas de verdade vão achar buracos |
| Terror | 5,5 | não se mede sem jogar, e metade dele é som |
| Animações e capturas | 6,5 | seis mortes próprias em que o corpo se parte; conferidas em sequência de imagens, não em movimento no jogo |
| Áudio | 4 | criado, mas não enviado nem ouvido no jogo |
| Jogabilidade | 6,5 | ciclo e ritmo provados com robôs; diversão, não |
| Multiplayer | 6,5 | sincronização simulada; nenhuma rede real |
| Equipamentos | 6 | todos reagem; equilíbrio não medido |
| Extração e progressão | 7 | quatro saídas, contas testadas; custo de cada melhoria é estimativa |
| Interface | 7 | consistente e conferida em dois tamanhos; toque real não |
| Engenharia | 7,5 | servidor manda em tudo que importa, salvamento robusto, testes do que o jogador vê |

### Notas do protocolo final (17)
Originalidade 8,5 · Diversão e ritmo 6,5 · Terror 5,5 · Visual 6,5 · Ambientes 7 · Procedural 8 · Criaturas e IA 7 · Animações 6,5 · Áudio 4 · Cooperação 6,5 ·
Equipamentos 6 · Extração 7 · Progressão 6,5 · Interface 7 · Desempenho 5,5 · Estabilidade e segurança 7,5 · Rejogabilidade 6,5. **Média: 6,6.**

As notas partem das do segundo crítico. Só capturas (de 6 para 6,5) e jogabilidade (de 6 para 6,5) subiram, porque os defeitos que ele descontou foram corrigidos.

## E. O que impede o 10
1. Abrir no Studio e corrigir o que só ele mostra.
2. Enviar os 180 sons e ouvir a mistura.
3. Uma partida com 2 a 6 pessoas de verdade, pelo menos uma no celular.
4. Medir quadros por segundo num celular simples.
5. Ajustar medo, dificuldade e preços com o que essas pessoas disserem.
