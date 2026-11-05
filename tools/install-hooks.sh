#!/bin/bash
# Installs a git pre-push hook that runs tools/pre-publish-check.sh, so a push is refused if the check fails.
set -euo pipefail
cd "$(dirname "$0")/.."
cat > .git/hooks/pre-push <<'HOOK'
#!/bin/bash
exec "$(git rev-parse --show-toplevel)/tools/pre-publish-check.sh"
HOOK
chmod +x .git/hooks/pre-push tools/pre-publish-check.sh
echo "Hook pre-push instalado: todo 'git push' passa por tools/pre-publish-check.sh."
