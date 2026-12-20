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
  schedule:
    - cron: "23 6 * * *"
  workflow_dispatch:

permissions: {}

jobs:
  audit:
    permissions:
      contents: read
    uses: sdubois/drupal-security-actions/.github/workflows/receiver.yml@v1
```

The receiver is read-only and exposes `affected`, `affected-advisories`, `test`,
`batch-key`, and `receiver-version` outputs. Composer findings are handled as
audit data rather than a failed step. The job fails only when an advisory
affects the repository's locked version (unless `fail-on-affected: false`), or
when the audit cannot run or return valid JSON.

Dispatcher events check only the advisories they carry. Scheduled and manual
(**Run workflow**) runs sweep instead: every Drupal package that `composer audit`
flags is treated as affected. The daily sweep catches an advisory whose
Composer audit data was not yet published when its dispatch arrived, and
advisories published before the repository was connected. Set
`fail-on-affected: false` to keep affected runs green, for example when an
update pull request is the notification.

## Audit plus draft update PR

```yaml
name: Drupal security update
on:
  repository_dispatch:
    types: [drupal-security-advisory]
  schedule:
    - cron: "23 6 * * *"
  workflow_dispatch:

permissions: {}

jobs:
  audit:
    permissions:
      contents: read
    uses: sdubois/drupal-security-actions/.github/workflows/receiver.yml@v1
    with:
      fail-on-affected: false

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

The workflow keeps **one rolling pull request per base branch** on the
`automation/drupal-security-updates-<base>` branch. Every run rebuilds that
branch from the current base: it audits the base branch's `composer.lock`,
updates every Drupal package with a security advisory plus the packages in the
incoming dispatch, and replaces the pull request's commit and description.
Several advisories arriving together therefore produce one pull request rather
than several that conflict in `composer.lock`. Merge it whenever it is ready;
the next advisory opens a fresh one. Its description lists the advisories it
fixes (comparing audits before and after the update), any Drupal advisory still
unfixed, and other Composer advisories it leaves alone. Commits pushed to the
branch by hand are replaced on the next rebuild. Runs for the same base branch
are serialized; if GitHub drops a queued run, the next run still includes its
updates because they come from the audit. Only `composer.lock` is committed.

Set `pull-request-mode: per-batch` to restore the earlier behavior of one
pull request per dispatch on a batch-specific branch. Those pull requests can
conflict with each other.

The caller grants `contents: write` so the workflow can push its update branch
and `pull-requests: write` so it can open the draft PR. It never pushes to the
base branch. Optional inputs are `base-branch`, `draft`, `php-version`,
`php-extensions`, `working-directory`, `upload-audit`, and `pull-request-mode`.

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
  schedule:
    - cron: "23 6 * * *"
  workflow_dispatch:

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
