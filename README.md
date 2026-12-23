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
`batch-key`, `receiver-version`, `psas`, `core-version`, `core-supported`, and
`audit-findings` outputs. `audit-findings` is true when `composer audit` reported
an advisory for any locked package, Drupal or not. On every run it also checks the locked `drupal/core` minor version
against Drupal.org's supported branches and warns in the job summary when it no
longer receives security updates. Composer findings are handled as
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
`php-extensions`, `working-directory`, `upload-audit`, `pull-request-mode`,
`update-scope`, and `app-client-id`.

**Required repository setting:** enable **Settings → Actions → General →
Workflow permissions → Allow GitHub Actions to create and approve pull
requests**. GitHub disables it by default, and `pull-requests: write` in the
workflow does not override it. For organization-owned repositories, the
organization's Actions settings must allow it too. Without it, the workflow
pushes its `automation/drupal-security-*` branch and then fails with "GitHub
Actions is not permitted to create or approve pull requests". If you set
`base-branch`, that branch must exist. Synthetic tests never open pull
requests, so a passing test does not confirm this setting.

### Update non-Drupal packages too

By default the workflow updates only Drupal packages and lists other Composer
advisories, such as ones for Guzzle or Symfony, in the pull request description.
Set `update-scope: all` to update every package that `composer audit` flags in
the same rolling pull request, and let the job run when the audit finds any
advisory, not only a Drupal one:

```yaml
  update:
    needs: audit
    if: ${{ always() && needs.audit.outputs.test != 'true' && (needs.audit.outputs.affected == 'true' || needs.audit.outputs['audit-findings'] == 'true') }}
    # ...permissions and uses as above
    with:
      # ...inputs as above
      update-scope: all
```

Dispatcher events concern Drupal advisories, so the daily scheduled run is what
picks up other packages' advisories. `update-scope` applies to the rolling mode.
A run that finds nothing to update exits without changing anything.

### Run CI on update pull requests

GitHub does not start other workflows for pull requests opened with the
workflow's `GITHUB_TOKEN`, so by default your CI does not run on update pull
requests. Closing and reopening the pull request starts it by hand. To run CI
automatically, let the workflow open the pull request with a different token.
Either option also removes the need for the repository setting above.

- **GitHub App (recommended):** create a GitHub App, or reuse one you own, with
  repository permissions **Contents: Read and write** and **Pull requests: Read
  and write**, and install it on the repository. Store its private key as a
  repository or organization secret, then pass its client ID and key:

  ```yaml
      with:
        # ...
        app-client-id: Iv23liExampleClientId
      secrets:
        app-private-key: ${{ secrets.DRUPAL_SECURITY_APP_PRIVATE_KEY }}
  ```

  The workflow mints a short-lived token limited to the calling repository and
  those two permissions.

- **Personal access token:** create a fine-grained token for the repository with
  **Contents** and **Pull requests** read and write, store it as a secret, and
  pass it instead:

  ```yaml
      secrets:
        pull-request-token: ${{ secrets.DRUPAL_SECURITY_PR_TOKEN }}
  ```

  Update pull requests then appear as opened by you, and the token expires.

### Test update pull requests without a token

Pull requests opened with `GITHUB_TOKEN` do not start `pull_request` workflows,
but they can start a workflow with `workflow_dispatch`. The update workflow
exposes `pull-request-operation` (`created`, `updated`, or `closed`),
`pull-request-number`, and `pull-request-branch`, so a caller job can start the
repository's tests on the update branch. A run started this way is not linked to
the pull request, so the job marks the branch's commit with a pending status,
which the pull request does show:

```yaml
  tests:
    needs: create-update-pr
    if: ${{ contains(fromJSON('["created", "updated"]'), needs.create-update-pr.outputs['pull-request-operation']) }}
    runs-on: ubuntu-latest
    permissions:
      actions: write
      contents: read # reads the update branch's commit in a private repository
      statuses: write
    steps:
      - env:
          GH_TOKEN: ${{ github.token }}
          BRANCH: ${{ needs.create-update-pr.outputs['pull-request-branch'] }}
        run: |
          set -euo pipefail
          sha=$(gh api "repos/$GITHUB_REPOSITORY/commits/$BRANCH" --jq .sha)
          gh api "repos/$GITHUB_REPOSITORY/statuses/$sha" -f state=pending -f context="Tests / PHPUnit"
          gh workflow run tests.yml --repo "$GITHUB_REPOSITORY" --ref "$BRANCH"
```

The tests workflow then publishes its result to the same status when it was
started this way:

```yaml
  report:
    needs: tests
    if: ${{ always() && github.event_name == 'workflow_dispatch' }}
    runs-on: ubuntu-latest
    permissions:
      statuses: write
    steps:
      - env:
          GH_TOKEN: ${{ github.token }}
          RESULT: ${{ needs.tests.result }}
        run: |
          if [[ "$RESULT" == success ]]; then state=success; else state=failure; fi
          gh api "repos/$GITHUB_REPOSITORY/statuses/$GITHUB_SHA" -f state="$state" -f context="Tests / PHPUnit" \
            -f target_url="$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID"
```

The tests workflow must exist on the default branch and on the base branch the
update branch is built from.

### Keep scheduled runs enabled

In a public repository, GitHub disables a workflow that has a schedule after 60
days without repository activity. The whole workflow stops, including
Dispatcher events, so a site that rarely changes can quietly lose its security
alerts. Private repositories are not affected. If the Actions tab shows the
workflow as disabled, select **Enable workflow**. For a rarely changed public
repository, consider leaving out `schedule:` and relying on Dispatcher events
and **Run workflow**.

## Drupal tests

`drupal-tests.yml` runs a Drupal site's own PHPUnit tests: the Unit, Kernel, and
Functional tests under `web/modules/custom`, `web/themes/custom`, and
`web/profiles/custom`. It also runs `composer validate`, which fails when
`composer.lock` no longer matches `composer.json`, and checks the PHP syntax of
custom code. Tests run against a MariaDB or MySQL service container and PHP's
built-in web server, routed like nginx, so no hosting-specific setup is needed.
Tests that need an installed copy of the site, such as Drupal Test Traits'
`ExistingSite` tests, are not run.

```yaml
name: Tests
on:
  pull_request:
    paths: [composer.json, composer.lock, .github/workflows/tests.yml]
  workflow_dispatch:

permissions: {}

concurrency:
  group: tests-${{ github.ref }}
  cancel-in-progress: true

jobs:
  tests:
    permissions:
      contents: read
    uses: sdubois/drupal-security-actions/.github/workflows/drupal-tests.yml@v1
    with:
      test-types: unit, kernel, functional
      database: mariadb:11.8
      php-version: "8.3"
      php-extensions: gd, intl, zip
```

Inputs: `test-types` (default `unit, kernel`), `database` (`mariadb:VERSION`,
`mysql:VERSION`, or `sqlite`; default `mariadb:11.8`), `php-version`,
`php-extensions`, `working-directory`, `web-root` (default `web`),
`system-packages` (Ubuntu packages, such as `ghostscript`), `node-version` and
`build-command` (for front-end assets the tests load), and `timeout-minutes`
(default 30). Match the database to production: SQLite, for example, formats
decimal values differently from MySQL and MariaDB.

GitHub bills each job by the minute, rounded up. Limiting `pull_request` to
Composer changes and starting the tests from the update workflow keeps runs to
the pull requests where dependency updates can break something.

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

## Notices: upcoming releases and unsupported core

Add this job to any caller to open an issue for each Drupal public service
announcement, such as a notice of an upcoming highly critical release, and an
issue when the site's Drupal core minor version no longer receives security
updates. The core issue closes itself once the site is on a supported version,
and an issue someone closes is never reopened.

```yaml
  notices:
    needs: audit
    if: ${{ always() && needs.audit.outputs.test != 'true' && (needs.audit.outputs.psas != '[]' || needs.audit.outputs['core-supported'] != '') }}
    permissions:
      issues: write
    uses: sdubois/drupal-security-actions/.github/workflows/create-notice-issues.yml@v1
    with:
      psas: ${{ needs.audit.outputs.psas }}
      core-version: ${{ needs.audit.outputs['core-version'] }}
      core-supported: ${{ needs.audit.outputs['core-supported'] }}
```

The support check runs on every event, so the job runs on every non-test event
for which Drupal.org's support data was available. PSAs arrive only through
Dispatcher events. Synthetic tests never create issues.

## Payload contract

The receiver validates the Dispatcher `source`, `test`, `batch_key`, and
batched `advisories` fields. It accepts canonical `SA-CORE`, `SA-CONTRIB`, and
`PSA` identifiers (advisory numbers with three or more digits), matches installed Composer packages, and supports both the
object and array forms of Composer audit JSON. Event data and all caller inputs
are treated as untrusted.

See [VERSIONING.md](VERSIONING.md) for release refs and
[SECURITY.md](SECURITY.md) for reporting vulnerabilities.
