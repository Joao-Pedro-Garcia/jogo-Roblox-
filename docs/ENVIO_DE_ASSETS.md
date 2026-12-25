# Enviar os sons para a sua conta

São 180 arquivos `.ogg` em `assets/audio`. Leva uns 15 minutos, quase tudo esperando.

**Limites do Roblox:** a quantidade de áudios por mês depende da conta (contas com identidade verificada têm limite bem maior).
O programa envia primeiro as criaturas e as músicas; se a cota acabar, rode de novo no mês seguinte e ele continua de onde parou.

1. Entre em <https://create.roblox.com/credentials> → **Create API Key**.
2. Em *Access Permissions*, escolha **Assets API** com **Read** e **Write**. Em *IP*, use o seu (ou `0.0.0.0/0` só durante o envio).
3. Copie a chave. **Não escreva a chave em arquivo do projeto nem mande por mensagem.**
4. Pegue o número do seu usuário (está no endereço do seu perfil) ou do grupo dono do jogo.
5. No computador com Python 3, dentro desta pasta:

```
export ROBLOX_API_KEY="cole-a-chave"          # Windows (PowerShell): $env:ROBLOX_API_KEY="cole-a-chave"
python3 tools/assets/upload.py --user SEU_NUMERO
```

6. O áudio passa por moderação. Depois de alguns minutos: `python3 tools/assets/upload.py --check --user SEU_NUMERO`
7. Os números dos sons vão sozinhos para `src/shared/Config/SoundIds.luau`. Rode `tools/build.sh` para gerar o `.rbxl` com som,
   ou cole o conteúdo desse arquivo no módulo `ReplicatedStorage/Shared/Config/SoundIds` dentro do Studio.
8. Apague a chave na página do passo 1.

## Criaturas importadas à mão (opcional, ainda não testado no Studio)

O jogo já traz a malha das criaturas embutida. Se preferir não ligar *Allow Mesh / Image APIs*, importe cada `.glb` de `assets/criaturas`
(Studio → *Import 3D*), ponha o Model em `ReplicatedStorage/HD` com o nome da criatura (`Surdina`, `Plantonista`…) e pronto: ele usa o importado.
