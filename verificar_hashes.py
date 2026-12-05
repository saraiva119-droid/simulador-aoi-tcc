#!/usr/bin/env python3
"""Confere a integridade do codigo congelado e dos resultados da campanha.

Uso: python3 verificar_hashes.py

1. Recalcula o SHA-256 das 28 fontes (data/*.json, *.m na raiz e matlab/*.m)
   e o agregado usado pelo simulador (aoi_provenance.m):
   sha256( caminho_relativo + LF + sha256_do_arquivo + LF ), em ordem de caminho.
2. Confere cada CSV de resultados/campanha_01 contra seu arquivo .integrity.json
   (tamanho em bytes e SHA-256). Arquivos grandes estao compactados em .gz
   e sao conferidos pelo conteudo descompactado.
"""
import gzip
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
AGREGADO_ESPERADO = "59418e1a60b7e666877b857e796187b2605d272ef61a6e1792c85a248c401bcb"


def ler(path: Path) -> bytes:
    """Le o arquivo; se so existir a versao .gz, le o conteudo descompactado."""
    if not path.exists() and path.with_name(path.name + ".gz").exists():
        return gzip.decompress(path.with_name(path.name + ".gz").read_bytes())
    return path.read_bytes()


def sha256(path: Path) -> str:
    return hashlib.sha256(ler(path)).hexdigest()


def conferir_fontes() -> bool:
    paths = ["data/Dados_Verificacao_Semana2.json"]
    paths += [p.name for p in ROOT.glob("*.m")]
    paths += ["matlab/" + p.name for p in (ROOT / "matlab").glob("*.m")]
    paths.sort()
    esperado = {}
    for linha in (ROOT / "SHA256SUMS_fontes.txt").read_text().splitlines():
        if linha.strip():
            h, p = linha.split(maxsplit=1)
            esperado[p.strip()] = h
    ok = True
    if sorted(esperado) != paths:
        print("Fontes diferentes das 28 registradas:", sorted(set(paths) ^ set(esperado)))
        ok = False
    concat = ""
    for p in paths:
        h = sha256(ROOT / p)
        concat += p + "\n" + h + "\n"
        if esperado.get(p) != h:
            print("Hash diferente:", p)
            ok = False
    agregado = hashlib.sha256(concat.encode("ascii")).hexdigest()
    print(f"Fontes: {len(paths)} arquivos; agregado {agregado}")
    if agregado != AGREGADO_ESPERADO:
        print("Agregado diferente do registrado no congelamento da versão 1.0.")
        ok = False
    return ok


def conferir_resultados() -> bool:
    ok = True
    pasta = ROOT / "resultados" / "campanha_01"
    for integ in sorted(pasta.glob("*.integrity.json")):
        meta = json.loads(integ.read_text())
        alvo = pasta / meta["file"]
        tamanho_ok = len(ler(alvo)) == meta["expected_bytes"]
        hash_ok = sha256(alvo) == meta["expected_sha256"]
        print(f"{meta['file']}: {'ok' if tamanho_ok and hash_ok else 'DIVERGENTE'}")
        ok &= tamanho_ok and hash_ok
    return ok


if __name__ == "__main__":
    fontes = conferir_fontes()
    resultados = conferir_resultados()
    print("Resultado geral:", "tudo confere" if fontes and resultados else "ha divergencias")
    sys.exit(0 if fontes and resultados else 1)
