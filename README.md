# Drupal Security Actions

Public reusable GitHub Actions workflows for repositories receiving
`drupal-security-advisory` repository-dispatch events from Drupal Security
Dispatcher.

The workflow source is public and auditable. Calling it does **not** give this
repository's maintainer access to the caller repository. Reusable workflows run
in the caller's GitHub Actions context and can receive only the caller's
`GITHUB_TOKEN`, limited to the permissions declared by the caller job. No
personal access token or access to the private Dispatcher repository is needed.

## Audit only

```yaml
name: Drupal security advisory
on:
  repository_dispatch:
    types: [drupal-security-advisory]

permissions: {}

jobs:
  audit:
    permissions:
      contents: read
    uses: sdubois/drupal-security-actions/.github/workflows/receiver.yml@v1
```

The receiver is read-only and exposes `affected`, `affected-advisories`, `test`,
`batch-key`, and `receiver-version` outputs. Composer findings are handled as
audit data rather than a failed step. The job fails only when a dispatched
advisory affects the repository's locked version, or when the audit cannot run
or return valid JSON.

## Audit plus draft update PR

```yaml
name: Drupal security update
on:
  repository_dispatch:
    types: [drupal-security-advisory]

permissions: {}

jobs:
  audit:
    permissions:
      contents: read
    uses: sdubois/drupal-security-actions/.github/workflows/receiver.yml@v1

  update:
    needs: audit
    if: ${{ always() && needs.audit.outputs.affected == 'true' && needs.audit.outputs.test != 'true' }}
    permissions:
      contents: write
      pull-requests: write
    uses: sdubois/drupal-security-actions/.github/workflows/create-update-pr.yml@v1
    with:
      affected-advisories: ${{ needs.audit.outputs['affected-advisories'] }}
      test: ${{ needs.audit.outputs.test == 'true' }}
      batch-key: ${{ needs.audit.outputs['batch-key'] }}
      base-branch: staging
      draft: true
      php-version: "8.3"
      php-extensions: gd, intl, pdo_mysql, zip
```

The caller grants `contents: write` so the workflow can push its unique
batch-specific branch and `pull-requests: write` so it can open the draft PR.
It never pushes to the base branch. Optional inputs are `base-branch`, `draft`,
`php-version`, `php-extensions`, `working-directory`, and `upload-audit`.

**Required repository setting:** enable **Settings → Actions → General →
Workflow permissions → Allow GitHub Actions to create and approve pull
requests**. GitHub disables it by default, and `pull-requests: write` in the
workflow does not override it. For organization-owned repositories, the
organization's Actions settings must allow it too. Without it, the workflow
pushes its `automation/drupal-security-*` branch and then fails with "GitHub
Actions is not permitted to create or approve pull requests". If you set
`base-branch`, that branch must exist. Synthetic tests never open pull
requests, so a passing test does not confirm this setting.

## Audit plus issues

```yaml
name: Drupal security issues
on:
  repository_dispatch:
    types: [drupal-security-advisory]

permissions: {}

jobs:
  audit:
    permissions:
      contents: read
    uses: sdubois/drupal-security-actions/.github/workflows/receiver.yml@v1

  issues:
    needs: audit
    if: ${{ always() && needs.audit.outputs.affected == 'true' && needs.audit.outputs.test != 'true' }}
    permissions:
      contents: read
      issues: write
    uses: sdubois/drupal-security-actions/.github/workflows/create-issues.yml@v1
    with:
      affected-advisories: ${{ needs.audit.outputs['affected-advisories'] }}
      test: ${{ needs.audit.outputs.test == 'true' }}
```

The caller grants `issues: write` to create, update, or reopen the single issue
identified by each canonical advisory ID. Synthetic tests never create issues.

## Payload contract

The receiver validates the Dispatcher `source`, `test`, `batch_key`, and
batched `advisories` fields. It accepts canonical `SA-CORE`, `SA-CONTRIB`, and
`PSA` identifiers (advisory numbers with three or more digits), matches installed Composer packages, and supports both the
object and array forms of Composer audit JSON. Event data and all caller inputs
are treated as untrusted.

See [VERSIONING.md](VERSIONING.md) for release refs and
[SECURITY.md](SECURITY.md) for reporting vulnerabilities.
