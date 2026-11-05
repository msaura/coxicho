#!/bin/bash
# Blocks publishing when anything personal would go public. Run before every push; the git pre-push hook
# (see tools/install-hooks.sh) runs it automatically. Checks the files, the commit history to be pushed
# and the commit messages for: logs/audio/keys, personal e-mails, tokens, personal paths, and any text
# the owner actually dictated (read from the local dictations.log).
set -uo pipefail
cd "$(dirname "$0")/.."
SELF=':(exclude)tools/pre-publish-check.sh'

BASE="${1:-origin/main}"
git rev-parse --verify -q "$BASE" >/dev/null || BASE="$(git rev-list --max-parents=0 HEAD | tail -1)"
RANGE="$BASE..HEAD"
bad=0
fail() { echo "  ✗ $1"; bad=1; }

echo "Verificando o que vai ser publicado ($RANGE)…"

# 1. Forbidden files anywhere in the tree or in the commits being pushed.
forbidden='(\.log$|\.wav$|\.aiff$|\.m4a$|\.mp3$|\.p12$|\.pem$|\.key$|\.cer$|\.env(\..*)?$|last-recording|dictations|\.sqlite$|\.db$)'
hits=$( { git ls-files; git log "$RANGE" --name-only --format= ; } | sort -u | grep -iE "$forbidden" | grep -v '^tools/')
[ -n "$hits" ] && fail "arquivos que não podem ser públicos:" && echo "$hits" | sed 's/^/      /'

# 2. E-mails other than the GitHub noreply addresses (tree + authors + messages).
mails=$( { git grep -hIoE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-zA-Z]{2,}' -- . "$SELF" ; git log "$RANGE" --format='%ae%n%ce%n%B' | grep -oE '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-zA-Z]{2,}' ; } 2>/dev/null \
  | sort -u | grep -viE '(@users\.noreply\.github\.com|^noreply@anthropic\.com)$')
[ -n "$mails" ] && fail "e-mails pessoais ou desconhecidos:" && echo "$mails" | sed 's/^/      /'

# 3. Tokens and private keys.
secrets=$(git grep -nIE '(gh[pousr]_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|BEGIN (RSA |EC |OPENSSH )?PRIVATE KEY|xox[bp]-[A-Za-z0-9-]{10,})' -- . "$SELF" 2>/dev/null)
[ -n "$secrets" ] && fail "possíveis tokens ou chaves:" && echo "$secrets" | sed 's/^/      /'

# 4. Personal paths (home folder, Dropbox).
paths=$( { git grep -nIE '/Users/[A-Za-z0-9._-]+|Dropbox' -- . "$SELF" ; git log "$RANGE" --format='%B' | grep -nE '/Users/[A-Za-z0-9._-]+|Dropbox' ; } 2>/dev/null)
[ -n "$paths" ] && fail "caminhos pessoais:" && echo "$paths" | sed 's/^/      /'

# 5. Anything the owner dictated: every phrase in the local log must be absent from files and messages.
LOG="$HOME/Library/Application Support/Coxicho/dictations.log"
if [ -f "$LOG" ]; then
  corpus=$( { git ls-files -z -- . "$SELF" | xargs -0 cat 2>/dev/null; git log "$RANGE" --format='%B'; } )
  leaked=0
  while IFS= read -r line; do
    phrase=$(printf '%s' "$line" | sed -nE 's/.*\| "(.*)"$/\1/p')
    [ ${#phrase} -ge 12 ] || continue
    # Compare 3-word windows, so partial quotes are caught too.
    words=($phrase); n=${#words[@]}; i=0
    while [ $((i+3)) -le "$n" ]; do
      chunk="${words[$i]} ${words[$((i+1))]} ${words[$((i+2))]}"
      if [ ${#chunk} -ge 12 ] && printf '%s' "$corpus" | grep -qiF -- "$chunk"; then
        fail "trecho de um ditado seu aparece no que vai ser publicado: \"$chunk\""; leaked=1; break
      fi
      i=$((i+1))
    done
    [ $leaked -eq 1 ] && break
  done < "$LOG"
fi

if [ $bad -ne 0 ]; then
  echo "BLOQUEADO: corrija o que está acima antes de publicar."
  exit 1
fi
echo "  ✓ nenhum log, áudio, chave, e-mail pessoal, caminho ou ditado no que vai ser publicado."
