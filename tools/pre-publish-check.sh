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
  # Compare 5-word windows of every dictated phrase (partial quotes are caught, everyday expressions are not).
  found=$( { git ls-files -z -- . "$SELF" | xargs -0 cat 2>/dev/null; git log "$RANGE" --format='%B'; } | python3 -I -c '
import re, sys
corpus = " ".join(sys.stdin.buffer.read().decode("utf-8", "ignore").lower().split())
for line in open(sys.argv[1], encoding="utf-8", errors="ignore"):
    m = re.search(r"\| \"(.*)\"$", line.rstrip("\n"))
    if not m: continue
    words = m.group(1).lower().split()
    size = min(5, len(words))
    for i in range(len(words) - size + 1):
        chunk = " ".join(words[i:i+size])
        if len(chunk) >= 20 and chunk in corpus:
            print(chunk); sys.exit(0)
' "$LOG" ) || fail "não consegui verificar os ditados"
  [ -n "$found" ] && fail "trecho de um ditado seu aparece no que vai ser publicado: \"$found\""
fi

if [ $bad -ne 0 ]; then
  echo "BLOQUEADO: corrija o que está acima antes de publicar."
  exit 1
fi
echo "  ✓ nenhum log, áudio, chave, e-mail pessoal, caminho ou ditado no que vai ser publicado."
