#!/usr/bin/env python3
"""Gera o .rbz de TESTE do STAND1_Memorial em teste/.

Não mexe no latest.json nem nos .rbz de versão estável: quem instala o de teste não
dispara nem recebe auto-update (a versão local, 8.x, é maior que a publicada).

Uso:  python3 STAND1_Memorial_Plugin/build_teste.py
A versão vem do loader (STAND1_Memorial_loader.rb). Para uma nova versão de teste,
suba o último número ali (8.0.0.1 -> 8.0.0.2) antes de rodar.
"""
import os
import re
import subprocess
import sys
import zipfile

RAIZ = os.path.dirname(os.path.abspath(__file__))
LOADER = os.path.join(RAIZ, "STAND1_Memorial_loader.rb")
PASTA = os.path.join(RAIZ, "STAND1_Memorial")
SAIDA = os.path.join(RAIZ, "teste")
IGNORAR_DIRS = {"tests", "__pycache__"}


def versao():
    txt = open(LOADER, encoding="utf-8").read()
    m = re.search(r'version\s*=\s*"([\d.]+)"', txt)
    if not m:
        sys.exit("Versão não encontrada no loader.")
    return m.group(1)


def arquivos():
    lista = [(LOADER, "STAND1_Memorial_loader.rb")]
    for dp, dns, fns in os.walk(PASTA):
        dns[:] = sorted(d for d in dns if d not in IGNORAR_DIRS)
        for fn in sorted(fns):
            full = os.path.join(dp, fn)
            rel = os.path.relpath(full, RAIZ).replace(os.sep, "/")
            lista.append((full, rel))
    return lista


def checar(lista):
    for full, rel in lista:
        if "\\" in rel:
            sys.exit(f"Barra invertida no caminho: {rel}")
        if rel.endswith(".rb"):
            r = subprocess.run(["ruby", "-c", full], capture_output=True, text=True)
            if r.returncode != 0:
                sys.exit(f"Sintaxe Ruby inválida em {rel}:\n{r.stderr}")
    pacote = {rel for _, rel in lista}
    for obrig in ("STAND1_Memorial_loader.rb", "STAND1_Memorial/core.rb", "STAND1_Memorial/ui2.html",
                  "STAND1_Memorial/classificacao.rb", "STAND1_Memorial/classificar_ui.rb",
                  "STAND1_Memorial/dialog.html", "STAND1_Memorial/barlow.css"):
        if obrig not in pacote:
            sys.exit(f"Falta no pacote: {obrig}")


def main():
    ver = versao()
    lista = arquivos()
    checar(lista)
    os.makedirs(SAIDA, exist_ok=True)
    destino = os.path.join(SAIDA, f"STAND1_Memorial_v{ver}.rbz")
    with zipfile.ZipFile(destino, "w", zipfile.ZIP_DEFLATED) as z:
        for full, rel in lista:
            z.write(full, rel)
    print(f"Gerado: {destino} ({os.path.getsize(destino) // 1024} KB, {len(lista)} arquivos)")


if __name__ == "__main__":
    main()
