#!/usr/bin/env python3
"""Envia o áudio (e os modelos, se houver) para o Roblox pela Open Cloud Assets API e grava SoundIds.luau.

Só usa a biblioteca padrão do Python. Passo a passo em docs/ENVIO_DE_ASSETS.md.

  export ROBLOX_API_KEY=...                        # nunca escreva a chave em arquivo do projeto
  python3 tools/assets/upload.py --user 123456     # ou --group 987654 (dono do jogo)
  python3 tools/assets/upload.py --check           # só atualiza moderação do que já foi enviado
  python3 tools/assets/upload.py --write-ids       # regrava SoundIds.luau a partir do manifesto (sem rede)

Pode interromper e rodar de novo: o manifesto guarda o que já foi, pelo conteúdo do arquivo.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
AUDIO_DIR = ROOT / "assets" / "audio"
MODEL_DIR = ROOT / "assets" / "models"
SOUNDS_LUAU = ROOT / "src/shared/Config/Sounds.luau"
IDS_LUAU = ROOT / "src/shared/Config/SoundIds.luau"
MANIFEST = ROOT / "tools" / "assets" / "manifest.json"
API = "https://apis.roblox.com/assets/v1"
TYPES = {".ogg": ("Audio", "audio/ogg"), ".fbx": ("Model", "model/fbx"), ".glb": ("Model", "model/gltf-binary")}
# se a cota mensal acabar no meio, o que mais faz falta já terá ido
PRIORITY = ("surdina_", "plantonista_", "observado_", "arquivista_", "acompanhante_", "inquilino_", "captura_",
            "mus_", "amb_")


class QuotaError(RuntimeError):
    pass


def sound_names() -> list[str]:
    """Nomes de arquivo esperados, lidos do contrato (passos ganham _1.._4)."""
    text = SOUNDS_LUAU.read_text(encoding="utf-8")
    block = text[text.index("Sounds.Names = {") : text.index("-- fim dos nomes")]
    names: list[str] = []
    for group, body in re.findall(r"(\w+) = \{(.*?)\}", block[block.index("{") + 1 :], re.S):
        for name in re.findall(r'"([^"]+)"', body):
            names += [f"{name}_{v}" for v in range(1, 5)] if group == "steps" else [name]
    return names


def load_manifest() -> dict:
    if MANIFEST.exists():
        return json.loads(MANIFEST.read_text(encoding="utf-8"))
    return {}


def save_manifest(manifest: dict) -> None:
    MANIFEST.parent.mkdir(parents=True, exist_ok=True)
    temp = MANIFEST.with_suffix(".tmp")
    temp.write_text(json.dumps(manifest, indent=1, sort_keys=True), encoding="utf-8")
    temp.replace(MANIFEST)  # troca atômica: interromper nunca deixa o arquivo pela metade


def write_ids(manifest: dict) -> int:
    ready = 0
    lines = ["--!strict", "-- GERADO por tools/assets/upload.py. 0 = ainda não enviado ou não aprovado (usa o plano B).",
             "local SoundIds: { [string]: number } = {"]
    for name in sound_names():
        entry = manifest.get(f"assets/audio/{name}.ogg", {})
        path = AUDIO_DIR / f"{name}.ogg"
        current = path.exists() and entry.get("sha256") == digest(path)
        asset = entry.get("assetId", 0) if current and entry.get("moderation") == "Approved" else 0
        ready += 1 if asset else 0
        lines.append(f'\t["{name}"] = {int(asset)},')
    lines += ["}", "return SoundIds", ""]
    IDS_LUAU.write_text("\n".join(lines), encoding="utf-8", newline="\n")
    return ready


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


class Client:
    def __init__(self, key: str, per_minute: int):
        self.key = key
        self.interval = 60.0 / max(per_minute, 1)
        self.last = 0.0

    def call(self, url: str, body: bytes | None = None, content_type: str | None = None) -> dict:
        for attempt in range(6):
            wait = self.last + self.interval - time.monotonic()
            if wait > 0:
                time.sleep(wait)
            self.last = time.monotonic()
            request = urllib.request.Request(url, data=body, method="POST" if body else "GET")
            request.add_header("x-api-key", self.key)
            if content_type:
                request.add_header("Content-Type", content_type)
            try:
                with urllib.request.urlopen(request, timeout=90) as response:
                    return json.loads(response.read().decode("utf-8"))
            except urllib.error.HTTPError as error:
                detail = error.read().decode("utf-8", "replace")[:500]
                if re.search("quota", detail, re.I):
                    raise QuotaError(detail) from error
                if error.code == 429 or (error.code >= 500 and body is None):
                    pause = float(error.headers.get("Retry-After") or 2 ** (attempt + 1))
                    print(f"  o Roblox pediu calma (HTTP {error.code}); esperando {pause:.0f} s")
                    time.sleep(pause)
                    continue
                if error.code in (401, 403):
                    raise SystemExit(f"Chave recusada (HTTP {error.code}). Confira a permissão Assets (read e write), "
                                     f"o IP liberado e se --user/--group é o dono da chave.\n{detail}") from error
                raise RuntimeError(f"HTTP {error.code}: {detail}") from error
            except urllib.error.URLError as error:
                # envio não é repetido sozinho: poderia criar o mesmo asset duas vezes
                if body is not None:
                    raise RuntimeError(f"falha de rede: {error.reason}") from error
                time.sleep(2 ** (attempt + 1))
        raise RuntimeError("o Roblox não respondeu depois de várias tentativas")

    def create(self, path: Path, asset_type: str, mime: str, creator: dict) -> str:
        meta = {"assetType": asset_type, "displayName": path.stem[:50],
                "description": "Não Saia com as Mãos Vazias: material original do jogo.",
                "creationContext": {"creator": creator}}
        boundary = uuid.uuid4().hex
        body = (
            f'--{boundary}\r\nContent-Disposition: form-data; name="request"\r\n'
            f"Content-Type: application/json\r\n\r\n{json.dumps(meta)}\r\n"
            f'--{boundary}\r\nContent-Disposition: form-data; name="fileContent"; filename="{path.name}"\r\n'
            f"Content-Type: {mime}\r\n\r\n"
        ).encode("utf-8") + path.read_bytes() + f"\r\n--{boundary}--\r\n".encode("utf-8")
        result = self.call(f"{API}/assets", body, f"multipart/form-data; boundary={boundary}")
        return result["path"]  # "operations/{id}": o processamento é assíncrono

    def poll(self, operation: str, tries: int = 20) -> dict | None:
        for attempt in range(tries):
            result = self.call(f"{API}/{operation}")
            if result.get("done"):
                return result
            time.sleep(min(1.5 ** attempt, 8))
        return None

    def moderation(self, asset_id: int) -> str:
        info = self.call(f"{API}/assets/{asset_id}")
        return (info.get("moderationResult") or {}).get("moderationState", "Reviewing")


def finish_operation(client: Client, entry: dict) -> None:
    result = client.poll(entry["operation"])
    if result is None:
        print("  ainda processando; rode de novo mais tarde")
        return
    del entry["operation"]
    if "error" in result:
        entry["error"] = result["error"].get("message", str(result["error"]))
        print(f"  recusado: {entry['error']}")
        return
    response = result["response"]
    entry["assetId"] = int(response["assetId"])
    entry["moderation"] = (response.get("moderationResult") or {}).get("moderationState", "Reviewing")
    print(f"  id {entry['assetId']} ({entry['moderation']})")


def files_to_send(include_models: bool) -> list[Path]:
    files = sorted(AUDIO_DIR.glob("*.ogg"))
    files.sort(key=lambda p: next((i for i, prefix in enumerate(PRIORITY) if p.stem.startswith(prefix)), len(PRIORITY)))
    if include_models and MODEL_DIR.is_dir():
        files += sorted(p for p in MODEL_DIR.iterdir() if p.suffix.lower() in (".fbx", ".glb"))
    return files


def main() -> int:
    parser = argparse.ArgumentParser(description="Envia os assets do jogo para o Roblox.")
    owner = parser.add_mutually_exclusive_group()
    owner.add_argument("--user", type=int, help="seu id de usuário (se o jogo é seu)")
    owner.add_argument("--group", type=int, help="id do grupo (se o jogo é do grupo)")
    parser.add_argument("--per-minute", type=int, default=30, help="chamadas por minuto (padrão 30)")
    parser.add_argument("--limit", type=int, help="envia no máximo N arquivos nesta rodada")
    parser.add_argument("--no-models", action="store_true", help="não envia assets/models")
    parser.add_argument("--check", action="store_true", help="só consulta moderação e operações pendentes")
    parser.add_argument("--write-ids", action="store_true", help="regrava SoundIds.luau sem usar a rede")
    args = parser.parse_args()

    manifest = load_manifest()
    if args.write_ids:
        print(f"SoundIds.luau gravado: {write_ids(manifest)} sons com id aprovado")
        return 0

    key = os.environ.get("ROBLOX_API_KEY", "").strip()
    missing = []
    if not key:
        missing.append("a variável de ambiente ROBLOX_API_KEY (chave da Open Cloud com Assets: read e write)")
    if not args.check and not args.user and not args.group:
        missing.append("o dono dos assets: --user SEU_ID ou --group ID_DO_GRUPO")
    if missing:
        print("Nada foi enviado. Falta:\n  - " + "\n  - ".join(missing) + "\nVeja docs/ENVIO_DE_ASSETS.md.")
        return 2

    client = Client(key, args.per_minute)
    creator = {"userId": str(args.user)} if args.user else {"groupId": str(args.group)}
    sent = 0
    failures = 0
    try:
        for path in files_to_send(not args.no_models):
            name = path.relative_to(ROOT).as_posix()
            sha = digest(path)
            entry = manifest.get(name, {})
            if entry.get("sha256") != sha:
                entry = {"sha256": sha}
            try:
                if "operation" in entry:
                    print(f"{name}: retomando")
                    finish_operation(client, entry)
                elif "assetId" in entry:
                    if entry.get("moderation") == "Reviewing":
                        entry["moderation"] = client.moderation(entry["assetId"])
                        print(f"{name}: moderação {entry['moderation']}")
                elif not args.check and (args.limit is None or sent < args.limit):
                    print(f"{name}: enviando")
                    entry.pop("error", None)
                    asset_type, mime = TYPES[path.suffix.lower()]
                    entry["operation"] = client.create(path, asset_type, mime, creator)
                    manifest[name] = entry
                    save_manifest(manifest)  # a partir daqui uma interrupção não duplica o envio
                    sent += 1
                    finish_operation(client, entry)
            except QuotaError:
                raise
            except RuntimeError as error:
                failures += 1
                print(f"  erro: {error}")
            if len(entry) > 1:
                manifest[name] = entry
                save_manifest(manifest)
    except QuotaError as error:
        print(f"Cota de envio do Roblox esgotada. O progresso está salvo; rode de novo quando renovar.\n{error}")
        failures += 1
    except KeyboardInterrupt:
        print("Interrompido. O progresso está salvo.")
    finally:
        save_manifest(manifest)
        ready = write_ids(manifest)

    pending = sum(1 for e in manifest.values() if "operation" in e or e.get("moderation") == "Reviewing")
    rejected = [n for n, e in manifest.items() if e.get("moderation") == "Rejected" or "error" in e]
    print(f"\nEnviados agora: {sent}. Sons prontos no jogo: {ready}/{len(sound_names())}. Aguardando: {pending}.")
    if pending:
        print("Rode 'python3 tools/assets/upload.py --check' daqui a alguns minutos.")
    if rejected:
        print("Recusados (o jogo usa o plano B): " + ", ".join(rejected))
    models = {n: e["assetId"] for n, e in manifest.items() if n.startswith("assets/models/") and "assetId" in e}
    if models:
        print("Modelos enviados (ids em tools/assets/manifest.json): " + ", ".join(f"{n}={i}" for n, i in models.items()))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
