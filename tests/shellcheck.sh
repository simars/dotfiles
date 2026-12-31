#!/usr/bin/env bash
# ShellCheck every shell script that is not a template: CI's lint job and tests/host-profiles.sh both run this, so a
# warning shows up before a push instead of after it.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v shellcheck > /dev/null 2>&1 || { echo "shellcheck is not installed" >&2; exit 127; }
# modify-json.sh is a Go template body (it starts with {{), not shell; templates are checked rendered by the tests.
echo '+ find . -type f -name "*.sh" -not -name "*.tmpl" -not -path "./.chezmoitemplates/modify-json.sh" -exec shellcheck {} +'
find . -type f -name "*.sh" -not -name "*.tmpl" -not -path "./.chezmoitemplates/modify-json.sh" -exec shellcheck {} +
