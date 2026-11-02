#!/usr/bin/env bash
# Runs the checks of .github/workflows/ci.yml (workflow "CI", job "validate") locally, same order:
#   Python 3.12 + requirements-dev.txt (in .venv), shell tools, scripts/validate.py, shellcheck on the
#   test scripts, scripts/test-validate.sh, scripts/test-install.sh.
# If ShellCheck is not installed, a temporary PATH shim runs the koalaman/shellcheck:v0.9.0 image (the
# ubuntu-24.04 runner version) through Docker, with the repo and $TMPDIR mounted at their own paths, so
# validate.py's install.sh check (absolute path) also runs, here and in the temp-dir validator tests.
# CI-only: the Release workflow (tag push; publishes a GitHub Release).
# Runs automatically on `git push` via the global pre-push hook.
set -euo pipefail
cd "$(dirname "$0")/.."

step() { printf '\n==> %s\n' "$*"; }

step "python 3.12 + requirements-dev.txt (if needed)"
if [ ! -x .venv/bin/python ] || ! .venv/bin/python -c 'import yaml' 2>/dev/null; then
  uv venv --quiet --python 3.12 .venv
  uv pip install --quiet --python .venv/bin/python -r requirements-dev.txt
fi
export PATH="$PWD/.venv/bin:$PATH"   # CI's python/python3 is the setup-python 3.12 with these deps

if ! command -v shellcheck >/dev/null 2>&1; then
  docker=$(command -v docker || echo "$HOME/.docker/bin/docker")
  [ -x "$docker" ] || { echo "verify: needs shellcheck or Docker" >&2; exit 1; }
  shim=$(mktemp -d "${TMPDIR:-/tmp}/shellcheck-shim.XXXXXX")
  trap 'rm -rf "$shim"' EXIT
  tmp_root=$(cd "${TMPDIR:-/tmp}" && pwd -P)   # the test scripts copy the repo under here
  cat > "$shim/shellcheck" <<SHIM
#!/usr/bin/env bash
exec "$docker" run --rm -i -v "$PWD:$PWD:ro" -v "$tmp_root:$tmp_root:ro" -w "\$(pwd -P)" koalaman/shellcheck:v0.9.0 "\$@"
SHIM
  chmod +x "$shim/shellcheck"
  export PATH="$shim:$PATH"
fi

step "shell tools"
command -v shellcheck zip unzip

step "validate skills and install.sh"
python scripts/validate.py

step "shellcheck test scripts"
shellcheck scripts/test-install.sh scripts/test-validate.sh

step "validator tests"
./scripts/test-validate.sh

step "installer tests"
./scripts/test-install.sh

printf '\nverify: all checks passed\n'
