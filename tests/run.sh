#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$root"

for fixture in real batched psa-only unaffected synthetic-test four-digit; do
  scripts/validate-advisories.sh payload "tests/fixtures/$fixture.json"
done
if scripts/validate-advisories.sh payload tests/fixtures/malformed.json; then
  echo "malformed payload unexpectedly passed" >&2
  exit 1
fi
scripts/validate-advisories.sh affected tests/fixtures/real.json

for shape in array object; do
  jq -f scripts/normalize-composer-audit.jq "tests/fixtures/audit-$shape.json" > "/tmp/audit-$shape.json"
  jq -e 'length == 1 and .[0].packageName == "drupal/core"' "/tmp/audit-$shape.json" >/dev/null
done

jq -n \
  --slurpfile installed tests/fixtures/batched.json \
  --slurpfile audit /tmp/audit-array.json \
  '{installed: $installed[0], audit: $audit[0]}' |
  jq -f scripts/select-affected.jq |
  jq -e 'length == 1 and .[0].advisory_id == "SA-CORE-2026-001"' >/dev/null

jq -n \
  --slurpfile installed tests/fixtures/unaffected.json \
  --slurpfile audit /tmp/audit-array.json \
  '{installed: $installed[0], audit: $audit[0]}' |
  jq -f scripts/select-affected.jq |
  jq -e 'length == 0' >/dev/null

grep -Eq "inputs.test == false.*client_payload.test != true" .github/workflows/create-update-pr.yml
grep -Eq "inputs.test == false.*client_payload.test != true" .github/workflows/create-issues.yml
grep -Fq '1|2|3) echo "findings=true"' .github/workflows/receiver.yml
grep -Fq "if: steps.audit.outputs.findings == 'true'" .github/workflows/receiver.yml
if grep -Fq 'continue-on-error: true' < <(grep -A4 -F 'name: Audit locked dependencies' .github/workflows/receiver.yml); then
  echo "Composer findings would still render the audit step as a failure" >&2
  exit 1
fi
jq -n \
  --slurpfile batch tests/fixtures/rolling-batch.json \
  --slurpfile audit tests/fixtures/rolling-before.json \
  '{batch: $batch[0], audit: $audit[0]}' |
  jq -r -f scripts/select-update-packages.jq > /tmp/rolling-packages.txt
diff <(printf '%s\n' drupal/geofield_map drupal/token drupal/unfixed drupal/webform) /tmp/rolling-packages.txt

jq -n \
  --slurpfile batch tests/fixtures/rolling-batch.json \
  --slurpfile before tests/fixtures/rolling-before.json \
  --slurpfile after tests/fixtures/rolling-after.json \
  '{batch: $batch[0], before: $before[0], after: $after[0]}' |
  jq -r -f scripts/update-pr-body.jq > /tmp/rolling-body.md
grep -Fq 'SA-CONTRIB-2026-0396' < <(awk '/^## Fixed/,/^## Updated/' /tmp/rolling-body.md)
grep -Fq 'SA-CONTRIB-2026-381' < <(awk '/^## Fixed/,/^## Updated/' /tmp/rolling-body.md)
grep -Fq 'SA-CONTRIB-2026-0416' < <(awk '/^## Updated/,/^## Still/' /tmp/rolling-body.md)
grep -Fq 'SA-CONTRIB-2026-100' < <(awk '/^## Still/,/^## Other/' /tmp/rolling-body.md)
grep -Fq 'composer/composer' < <(awk '/^## Other/,0' /tmp/rolling-body.md)
if grep -Fq 'SA-CONTRIB-2026-0415' /tmp/rolling-body.md; then
  echo "an advisory already in the audit data was listed as unconfirmed" >&2
  exit 1
fi

jq -f scripts/sweep-advisories.jq tests/fixtures/sweep-audit.json > /tmp/sweep-advisories.json
scripts/validate-advisories.sh affected /tmp/sweep-advisories.json
jq -e '[.[] | "\(.advisory_id) \(.composer_package)"] ==
  ["SA-CONTRIB-2026-0396 drupal/webform", "SA-CORE-2026-020 drupal/core"]' /tmp/sweep-advisories.json >/dev/null
jq -e 'length == 0' < <(jq -f scripts/sweep-advisories.jq <<< '[]') >/dev/null
grep -Fq "if: steps.affected.outputs.vulnerable == 'true' && inputs.fail-on-affected" .github/workflows/receiver.yml

# The reusable workflows cannot read this repository's scripts at run time, so
# they embed them. Every script line must appear verbatim in its workflow.
for pair in select-update-packages.jq:create-update-pr.yml update-pr-body.jq:create-update-pr.yml \
  sweep-advisories.jq:receiver.yml; do
  script="scripts/${pair%%:*}"
  workflow=".github/workflows/${pair#*:}"
  while IFS= read -r line; do
    [[ -z "${line// }" ]] && continue
    grep -Fq -- "$line" "$workflow" || {
      echo "$script is out of sync with $workflow: $line" >&2
      exit 1
    }
  done < "$script"
done
# shellcheck disable=SC2016 # A literal GitHub expression, not a shell expansion.
grep -Fq 'add-paths: ${{ steps.config.outputs.lockfile }}' .github/workflows/create-update-pr.yml
if grep -E '^\s+(printf|jq|composer).*> *(affected-advisories|pull-request-body|composer-audit)' .github/workflows/create-update-pr.yml; then
  echo "create-update-pr.yml writes scratch files into the checkout" >&2
  exit 1
fi

# A caller-supplied App or personal token must take precedence so CI runs on the
# pull request; GITHUB_TOKEN remains the fallback.
# shellcheck disable=SC2016 # A literal GitHub expression, not a shell expansion.
grep -Fq 'token: ${{ steps.app-token.outputs.token || secrets.pull-request-token || github.token }}' .github/workflows/create-update-pr.yml
grep -Fq 'permission-pull-requests: write' .github/workflows/create-update-pr.yml

history=tests/fixtures/core/history.xml
expect_core() {
  local lock=$1 history=$2 expected=$3 actual
  actual=$(scripts/core-support.sh "$lock" "$history" | tr '\n' ' ')
  [[ "$actual" == "$expected" ]] || { echo "core-support $lock: expected '$expected', got '$actual'" >&2; exit 1; }
}
expect_core tests/fixtures/core/lock-11.5.1.json "$history" "core-version=11.5.1 core-supported=true "
expect_core tests/fixtures/core/lock-11.3.10.json "$history" "core-version=11.3.10 core-supported=false "
expect_core tests/fixtures/core/lock-v10.6.2.json "$history" "core-version=10.6.2 core-supported=true "
expect_core tests/fixtures/core/lock-11.x-dev.json "$history" "core-version= core-supported= "
expect_core tests/fixtures/core/lock-none.json "$history" "core-version= core-supported= "
expect_core tests/fixtures/core/lock-11.5.1.json /nonexistent "core-version=11.5.1 core-supported= "

# The receiver embeds the marked section of core-support.sh verbatim.
sed -n '/^# BEGIN embedded in receiver.yml$/,/^# END embedded in receiver.yml$/p' scripts/core-support.sh |
  sed '1d;$d' | while IFS= read -r line; do
  [[ -z "${line// }" ]] && continue
  grep -Fq -- "$line" .github/workflows/receiver.yml || {
    echo "scripts/core-support.sh is out of sync with receiver.yml: $line" >&2
    exit 1
  }
done
for output in psas core-version core-supported audit-findings; do
  grep -Eq "^      $output:\$" .github/workflows/receiver.yml || { echo "receiver.yml does not expose $output" >&2; exit 1; }
done
grep -Fq "if: inputs.test == false && github.event.client_payload.test != true" .github/workflows/create-notice-issues.yml

# Scope "all" also updates non-Drupal packages and reports them as fixed or still affected.
jq -n --slurpfile batch tests/fixtures/rolling-batch.json --slurpfile audit tests/fixtures/rolling-before.json \
  '{batch: $batch[0], audit: $audit[0], scope: "all"}' | jq -r -f scripts/select-update-packages.jq > /tmp/rolling-all.txt
diff <(printf '%s\n' composer/composer drupal/geofield_map drupal/token drupal/unfixed drupal/webform) /tmp/rolling-all.txt
grep -Fxq composer/composer < <(jq -n --slurpfile audit tests/fixtures/rolling-before.json \
  '{batch: [], audit: $audit[0], scope: "all"}' | jq -r -f scripts/select-update-packages.jq)
invalid=$(jq -n '{batch: [], audit: [{packageName: "evil/../name"}, {packageName: "Bad/Upper"}], scope: "all"}' |
  jq -r -f scripts/select-update-packages.jq)
[[ -z "$invalid" ]] || { echo "invalid package names were selected: $invalid" >&2; exit 1; }
jq -n --slurpfile batch tests/fixtures/rolling-batch.json --slurpfile before tests/fixtures/rolling-before.json \
  --slurpfile after tests/fixtures/rolling-after.json '{batch: $batch[0], before: $before[0], after: $after[0], scope: "all"}' |
  jq -r -f scripts/update-pr-body.jq > /tmp/rolling-body-all.md
grep -Fq 'composer/composer' < <(awk '/^## Still/,0' /tmp/rolling-body-all.md)
if grep -Fq '## Other Composer advisories' /tmp/rolling-body-all.md; then
  echo "scope all left an advisory outside the update" >&2
  exit 1
fi
grep -Fq 'Updates every package that has a security advisory' /tmp/rolling-body-all.md
# composer update without package names would update everything.
# shellcheck disable=SC2016 # A literal shell expression, not an expansion.
grep -Fq 'if (( ${#packages[@]} == 0 )); then' .github/workflows/create-update-pr.yml

# One package without a fixed release must not block updates to the others.
# shellcheck disable=SC2016 # A literal shell expression, not an expansion.
grep -Fq 'composer update "${packages[@]}" "${blocking[@]}" --with-all-dependencies' .github/workflows/create-update-pr.yml

# The update workflow reports what it did so callers can start tests on its branch.
for output in pull-request-operation pull-request-number pull-request-branch; do
  grep -Eq "^      $output:\$" .github/workflows/create-update-pr.yml || { echo "create-update-pr.yml does not expose $output" >&2; exit 1; }
done
# Drupal tests must route directories to Drupal and use an absolute router path.
# shellcheck disable=SC2016 # Literal shell expressions, not expansions.
grep -Fq 'php -S 127.0.0.1:8888 -t "$project/$WEB_ROOT" "$router"' .github/workflows/drupal-tests.yml
grep -Fq "if (\$path !== '/' && is_file(\$root . \$path)) {" .github/workflows/drupal-tests.yml

echo "Payload and audit fixture tests passed."
