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
echo "Payload and audit fixture tests passed."
