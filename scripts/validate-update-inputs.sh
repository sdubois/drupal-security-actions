#!/usr/bin/env bash
set -euo pipefail

: "${GITHUB_WORKSPACE:?}"
: "${WORKING_DIRECTORY:?}"
: "${BASE_BRANCH:?}"
: "${PHP_VERSION:?}"
: "${PHP_EXTENSIONS:=}"

[[ "$WORKING_DIRECTORY" != /* && "$WORKING_DIRECTORY" != *$'\n'* ]] || exit 1
[[ "$PHP_VERSION" =~ ^[0-9]+\.[0-9]+$ ]] || exit 1
[[ "$PHP_EXTENSIONS" =~ ^[A-Za-z0-9_,-]*([[:space:]][A-Za-z0-9_,-]+)*$ ]] || exit 1
git check-ref-format --branch "$BASE_BRANCH" >/dev/null

candidate=$(realpath "$GITHUB_WORKSPACE/$WORKING_DIRECTORY")
case "$candidate/" in
  "$GITHUB_WORKSPACE/"*) ;;
  *) echo "working-directory escapes the repository" >&2; exit 1 ;;
esac
[[ -f "$candidate/composer.json" && -f "$candidate/composer.lock" ]] || {
  echo "working-directory must contain composer.json and composer.lock" >&2
  exit 1
}
printf 'directory=%s\n' "$candidate" >> "${GITHUB_OUTPUT:?}"

