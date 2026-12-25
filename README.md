# NÃO SAIA COM AS MÃOS VAZIAS

Terror cooperativo de investigação para Roblox, de 1 a 6 pessoas. Vocês descem em prédios do extinto Instituto Nonada de Física do Vazio
para descobrir **quem** sumiu, **onde** e **o que** ocupou o lugar. A regra da casa está no título.

## Abrir e jogar no Roblox Studio (5 minutos)

1. Baixe o arquivo **`NaoSaiaComAsMaosVazias.rbxl`** desta pasta e abra com dois cliques (ou Studio → *File → Open from File*).
   A pasta `PREVIA`, em Workspace, é só para ver o mapa parado. O jogo a apaga ao começar e gera um mapa novo a cada partida.
2. **Publique uma vez** (*File → Publish to Roblox*), mesmo que deixe privado. Sem isso o Roblox não permite salvar progresso.
3. Em *File → Game Settings → Security*, ligue:
   - **Enable Studio Access to API Services** (progresso salvo também no teste);
   - **Allow Mesh / Image APIs** (corpo esculpido das criaturas. Desligado, elas aparecem numa versão simples, feita de peças).
4. Aperte **Play (F5)**. Você nasce no Depósito 9. Vá até o relógio de ponto e aperte **E** para descer.
5. Com amigos ou sozinho simulando: aba *Test → Clients and Servers*, escolha **6 players**, *Start*.

Se algo falhar, abra *View → Output* e me mande o texto vermelho.

## Controles

| | Computador | Celular |
|---|---|---|
| Andar / olhar | WASD + mouse | dedo esquerdo / dedo direito |
| Interagir | E (F para a segunda opção) | toque na etiqueta |
| Usar o que está na mão | clique (direito: modo) | USAR / MODO |
| Correr / agachar | Shift / C | botões |
| Trocar de bolso / esvaziar a mão | 1–6 ou roda / Q | toque no bolso |
| Largar | G | LARGAR |
| Prancheta / rádio / menu | Tab / R / M | botões no alto |

Controle de videogame também funciona.

## O som

O jogo tem **180 sons próprios** em `assets/audio`, feitos por programa, sem direitos de terceiros. O Roblox só toca áudio enviado
pela sua conta. Enquanto eles não forem enviados, o jogo usa um plano B com os poucos sons embutidos: funciona, mas assusta bem menos.
Passo a passo em [`docs/ENVIO_DE_ASSETS.md`](docs/ENVIO_DE_ASSETS.md).

## Onde está cada coisa

| Pasta | O que tem |
|---|---|
| `docs/PASSAGEM.md` | por onde começar no Studio, roteiro de testes e suspeitos |
| `docs/RELATORIO.md` | o que foi testado, o que não foi, notas honestas e o que falta |
| `docs/GDD.md` | história, criaturas, regras do jogo |
| `docs/ARQUITETURA.md` | como o código se organiza |
| `src/` | o jogo (servidor, cliente, conteúdo) |
| `assets/criaturas` | as seis criaturas em `.blend` e `.glb` |
| `tools/` e `tests/` | motor simulado e testes (não vão para o jogo) |

Para regravar o `.rbxl` depois de mexer no código: `tools/build.sh`.
