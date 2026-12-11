#!/usr/bin/env bash
# Removes MCUpscaler's build outputs and local Gradle caches.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

REMOVE_RUN=0
REMOVE_DEPS=0

usage() {
	cat <<'EOF'
Usage: ./clean.sh [--run] [--deps] [--all]

  --run    Also remove the local game run directory (run/), including worlds.
  --deps   Also remove the downloaded native SDKs in _deps/.
  --all    Both --run and --deps.
  --help   Show this help.

By default removes build/, .gradle/ and out/. Source files, the run directory,
and prebuilt natives are left untouched.
EOF
}

step() {
	printf '\n==> %s\n' "$*"
}

for arg in "$@"; do
	case "$arg" in
		-h|--help)
			usage
			exit 0
			;;
		--run)
			REMOVE_RUN=1
			;;
		--deps)
			REMOVE_DEPS=1
			;;
		--all)
			REMOVE_RUN=1
			REMOVE_DEPS=1
			;;
		*)
			printf 'error: unknown option: %s\n' "$arg" >&2
			usage >&2
			exit 2
			;;
	esac
done

# Stop Gradle first so it does not keep locks or recreate .gradle while we delete it.
if [ -x ./gradlew ] && command -v java >/dev/null 2>&1; then
	./gradlew --stop >/dev/null 2>&1 || true
fi

step "Removing build outputs"
rm -rf build .gradle out
rm -f hs_err_*.log

if [ "$REMOVE_RUN" -eq 1 ]; then
	step "Removing the game run directory"
	rm -rf run
fi

if [ "$REMOVE_DEPS" -eq 1 ]; then
	step "Removing downloaded native SDKs"
	rm -rf _deps
fi

step "Clean"
