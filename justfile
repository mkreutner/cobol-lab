# justfile — cobol-lab
# Pilote le conteneur GnuCOBOL (docker-compose.yml) depuis l'hôte.
#
#   just              → liste des recettes
#   just setup        → génère .env à partir de .env.sample (UID/GID/USERNAME locaux)
#   just build        → construit l'image
#   just run hello    → compile src/hello.cob puis exécute bin/hello
#   just shell        → bash dans le conteneur
#   just tool-list    → liste les tools (sources/app/tools/)
#   just tool-run 01 lstcpt → compile tools/01_*/lstcpt.cob (format fixe) puis l'exécute
#
# Les sources COBOL vivent dans sources/app/src/, les binaires dans sources/app/bin/
# (sources/app est monté dans le conteneur comme répertoire de travail).

set dotenv-load := true
set shell := ["bash", "-euo", "pipefail", "-c"]

# ---------------------------------------------------------------------------
# Variables (surchargeables : `just format=fixed compile hello`)
# ---------------------------------------------------------------------------

compose   := "docker compose"
service   := "app"
src       := "src"
bin       := "bin"
format    := "free"                     # free | fixed
cobc_std  := "default"                  # default | cobol2014 | ibm | mf | ...
cobc_opts := "-Wall"                    # options supplémentaires passées à cobc

format_flag := if format == "free" { "-free" } else { "" }

# Exécute une commande dans un conteneur jetable (pas besoin de `just up`)
_run := compose + " run --rm " + service

# ---------------------------------------------------------------------------
# Par défaut : lister les recettes
# ---------------------------------------------------------------------------

default:
    @just --list --unsorted

# ---------------------------------------------------------------------------
# Environnement
# ---------------------------------------------------------------------------

# Génère .env à partir de .env.sample avec l'UID/GID/USERNAME de l'utilisateur courant
setup:
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -f .env ]; then
        echo ".env existe déjà — rien à faire (supprime-le pour le régénérer)."
        exit 0
    fi
    sed -e "s/^UID=.*/UID=$(id -u)/" \
        -e "s/^GID=.*/GID=$(id -g)/" \
        -e "s/^USERNAME=.*/USERNAME=$(id -un)/" \
        .env.sample > .env
    mkdir -p sources/app/src sources/app/bin
    echo ".env généré :"
    cat .env

# Construit l'image Docker
build: _need-env
    {{compose}} build

# Reconstruit l'image sans cache
rebuild: _need-env
    {{compose}} build --no-cache

# Démarre le conteneur en arrière-plan (optionnel : les recettes utilisent des conteneurs jetables)
up: _need-env
    {{compose}} up -d

# Arrête et supprime le conteneur
down:
    {{compose}} down

# Ouvre un shell bash dans le conteneur
shell: _need-env
    {{_run}} bash

# Exécute une commande arbitraire dans le conteneur : `just exec cobc --info`
exec +cmd: _need-env
    {{_run}} {{cmd}}

# Affiche la version et la configuration de GnuCOBOL
version: _need-env
    {{_run}} cobc --version

# ---------------------------------------------------------------------------
# Compilation / exécution
# ---------------------------------------------------------------------------

# Compile src/<prog>.cob en exécutable bin/<prog>
compile prog: _need-env
    @mkdir -p sources/app/{{bin}}
    {{_run}} cobc -x {{format_flag}} -std={{cobc_std}} {{cobc_opts}} \
        -o {{bin}}/{{prog}} {{src}}/{{prog}}.cob

# Compile puis exécute bin/<prog> (arguments optionnels passés au programme)
run prog *args: (compile prog)
    {{_run}} ./{{bin}}/{{prog}} {{args}}

# Exécute bin/<prog> sans recompiler
exec-bin prog *args: _need-env
    {{_run}} ./{{bin}}/{{prog}} {{args}}

# Vérifie la syntaxe sans produire de binaire
check prog: _need-env
    {{_run}} cobc -fsyntax-only {{format_flag}} -std={{cobc_std}} {{cobc_opts}} \
        {{src}}/{{prog}}.cob

# Compile tous les src/*.cob
compile-all: _need-env
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    for f in sources/app/{{src}}/*.cob; do
        p=$(basename "$f" .cob)
        echo "== $p"
        just format={{format}} cobc_std={{cobc_std}} cobc_opts="{{cobc_opts}}" compile "$p"
    done

# Liste les programmes sources et les binaires présents
list:
    @echo "Sources (sources/app/{{src}}) :"; ls -1 sources/app/{{src}}/*.cob 2>/dev/null | xargs -rn1 basename || true
    @echo; echo "Binaires (sources/app/{{bin}}) :"; ls -1 sources/app/{{bin}} 2>/dev/null || true

# Crée un nouveau programme src/<name>.cob à partir du squelette
new name:
    #!/usr/bin/env bash
    set -euo pipefail
    target="sources/app/{{src}}/{{name}}.cob"
    if [ -e "$target" ]; then echo "$target existe déjà."; exit 1; fi
    mkdir -p "$(dirname "$target")"
    prog_id=$(echo "{{name}}" | tr '[:lower:]_' '[:upper:]-')
    sed "s/@PROGRAM_ID@/$prog_id/g; s/@DATE@/$(date +%Y-%m-%d)/" sources/app/templates/program.cob > "$target"
    echo "Créé : $target"

# Supprime les binaires compilés
clean:
    rm -rf sources/app/{{bin}}/*

# ---------------------------------------------------------------------------
# Tools (sources/app/tools/NN_nom/ : tool.md + un ou plusieurs programmes .cob)
# Les tools sont compilés en FORMAT FIXE (cobc -fixed), comme du code legacy.
# `just tool-run 01` compile et exécute tool.cob ; autre programme du dossier : `just tool-run 01 lstcpt`
# Le dossier du tool est ajouté aux chemins de recherche des COPY (-I).
# ---------------------------------------------------------------------------

tool_dir := "tools"

# Liste les tools disponibles
tool-list:
    @ls -1d sources/app/{{tool_dir}}/*/ 2>/dev/null | xargs -rn1 basename || echo "(aucun tool)"

# Compile tools/<tool>/<file>.cob (format fixe) -> bin/<tool>_<file>
tool-compile tool file="tool": _need-env
    #!/usr/bin/env bash
    set -euo pipefail
    dir=$(just _tool-dir "{{tool}}")
    mkdir -p sources/app/{{bin}}
    {{_run}} cobc -x -fixed -std={{cobc_std}} {{cobc_opts}} -I {{tool_dir}}/${dir} \
        -o {{bin}}/${dir}_{{file}} {{tool_dir}}/${dir}/{{file}}.cob

# Compile puis exécute tools/<tool>/<file>.cob
tool-run tool file="tool" *args: (tool-compile tool file)
    #!/usr/bin/env bash
    set -euo pipefail
    dir=$(just _tool-dir "{{tool}}")
    {{_run}} ./{{bin}}/${dir}_{{file}} {{args}}

# Vérifie la syntaxe de tools/<tool>/<file>.cob sans produire de binaire
tool-check tool file="tool": _need-env
    #!/usr/bin/env bash
    set -euo pipefail
    dir=$(just _tool-dir "{{tool}}")
    {{_run}} cobc -fsyntax-only -fixed -std={{cobc_std}} {{cobc_opts}} -I {{tool_dir}}/${dir} \
        {{tool_dir}}/${dir}/{{file}}.cob

# Résout "01" ou "01_hello" vers le nom du dossier du tool
_tool-dir tool:
    #!/usr/bin/env bash
    set -euo pipefail
    shopt -s nullglob
    matches=(sources/app/{{tool_dir}}/{{tool}}*/)
    if [ ${#matches[@]} -eq 0 ]; then echo "Aucun tool ne correspond à '{{tool}}' (voir : just tool-list)" >&2; exit 1; fi
    if [ ${#matches[@]} -gt 1 ]; then echo "Plusieurs tools correspondent à '{{tool}}' : ${matches[*]}" >&2; exit 1; fi
    basename "${matches[0]}"

# ---------------------------------------------------------------------------
# Interne
# ---------------------------------------------------------------------------

_need-env:
    @[ -f .env ] || { echo "Fichier .env manquant -> lance d'abord : just setup"; exit 1; }
