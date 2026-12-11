#!/usr/bin/env bash
# Builds MCUpscaler. On macOS, installs the required build tools with Homebrew.
set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

SKIP_DEPS=0
GRADLE_ARGS=()

usage() {
	cat <<'EOF'
Usage: ./build.sh [--skip-deps] [gradle options...]

  --skip-deps   Do not install missing dependencies; fail if Java 25 is absent.
  --help        Show this help.

On macOS this checks for Xcode Command Line Tools and installs openjdk@25 with
Homebrew if no Java 25 is installed. Extra arguments are passed to Gradle.

Examples:
  ./build.sh
  ./build.sh --skip-deps
  ./build.sh --info
EOF
}

step() {
	printf '\n==> %s\n' "$*"
}

fail() {
	printf 'error: %s\n' "$*" >&2
	exit 1
}

for arg in "$@"; do
	case "$arg" in
		-h|--help)
			usage
			exit 0
			;;
		--skip-deps)
			SKIP_DEPS=1
			;;
		*)
			GRADLE_ARGS+=("$arg")
			;;
	esac
done

OS="$(uname -s)"

ensure_homebrew() {
	if command -v brew >/dev/null 2>&1; then
		return
	fi
	if [ "${AUTO_INSTALL_HOMEBREW:-0}" != "1" ]; then
		cat >&2 <<'EOF'
Homebrew is required to install the macOS build dependencies.

Install it from https://brew.sh/ and rerun this script, or rerun with:
  AUTO_INSTALL_HOMEBREW=1 ./build.sh
EOF
		exit 1
	fi
	step "Installing Homebrew"
	NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
	if [ -x /opt/homebrew/bin/brew ]; then
		eval "$(/opt/homebrew/bin/brew shellenv)"
	elif [ -x /usr/local/bin/brew ]; then
		eval "$(/usr/local/bin/brew shellenv)"
	fi
	command -v brew >/dev/null 2>&1 || fail "Homebrew installation did not complete."
}

java_major() {
	"$1/bin/java" -version 2>&1 | awk -F'"' '/version/ {split($2, v, "."); print v[1]; exit}'
}

find_java25() {
	if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ] && [ "$(java_major "$JAVA_HOME")" = "25" ]; then
		printf '%s\n' "$JAVA_HOME"
		return 0
	fi
	if [ "$OS" = "Darwin" ] && [ -x /usr/libexec/java_home ]; then
		local found
		if found="$(/usr/libexec/java_home -v 25 2>/dev/null)" \
			&& [ -x "$found/bin/java" ] && [ "$(java_major "$found")" = "25" ]; then
			printf '%s\n' "$found"
			return 0
		fi
	fi
	if command -v brew >/dev/null 2>&1; then
		local prefix found
		if prefix="$(brew --prefix openjdk@25 2>/dev/null)"; then
			found="$prefix/libexec/openjdk.jdk/Contents/Home"
			if [ -x "$found/bin/java" ] && [ "$(java_major "$found")" = "25" ]; then
				printf '%s\n' "$found"
				return 0
			fi
		fi
	fi
	if command -v java >/dev/null 2>&1; then
		local found
		found="$("$(command -v java)" -XshowSettings:properties -version 2>&1 | awk -F' = ' '/java.home =/ {print $2; exit}')"
		if [ -n "$found" ] && [ -x "$found/bin/java" ] && [ "$(java_major "$found")" = "25" ]; then
			printf '%s\n' "$found"
			return 0
		fi
	fi
	return 1
}

if [ "$OS" = "Darwin" ]; then
	if [ "$SKIP_DEPS" -eq 0 ]; then
		ensure_homebrew

		step "Checking Xcode Command Line Tools"
		if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find clang >/dev/null 2>&1; then
			printf 'Xcode Command Line Tools are required for the macOS native bridge.\n' >&2
			xcode-select --install >/dev/null 2>&1 || true
			fail "Finish installing the Xcode Command Line Tools, then rerun ./build.sh."
		fi
	fi

	if ! JAVA25_HOME="$(find_java25)"; then
		if [ "$SKIP_DEPS" -eq 1 ]; then
			fail "Java 25 is required. Install it with: brew install openjdk@25"
		fi
		step "Installing Java 25 with Homebrew"
		HOMEBREW_NO_INSTALL_CLEANUP=1 brew install openjdk@25
		JAVA25_HOME="$(find_java25)" || fail "Java 25 was installed but could not be found."
	fi
else
	step "Checking Java 25"
	if ! JAVA25_HOME="$(find_java25)"; then
		fail "Java 25 is required to build this project. Install a JDK 25 and set JAVA_HOME."
	fi
fi

export JAVA_HOME="$JAVA25_HOME"
export PATH="$JAVA_HOME/bin:$PATH"

step "Java: $("$JAVA_HOME/bin/java" -version 2>&1 | head -n 1)"
step "Building MCUpscaler"

if [ "${#GRADLE_ARGS[@]}" -gt 0 ]; then
	"$ROOT/gradlew" --no-daemon build "${GRADLE_ARGS[@]}"
else
	"$ROOT/gradlew" --no-daemon build
fi

JAR="$(ls -1t "$ROOT"/build/libs/mcupscaler-*.jar 2>/dev/null | head -n 1 || true)"
if [ -n "$JAR" ]; then
	step "Built $JAR"
fi
