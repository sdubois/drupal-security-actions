# Security policy

Please report suspected vulnerabilities privately through GitHub's **Report a
vulnerability** feature for this repository. Do not open a public issue with
exploit details or sensitive caller-repository information.

Only the current major reusable workflow (`v1`) receives security fixes. The
workflows use the caller repository's short-lived `GITHUB_TOKEN` and only the
permissions explicitly granted by the caller job. They do not request secrets,
personal access tokens, or access to Drupal Security Dispatcher's private
implementation.

All event payload fields and caller inputs are untrusted. Canonical advisory
IDs, URLs, Composer package names, Git refs, PHP settings, paths, and batch keys
are validated before use. Third-party actions are pinned to full commit SHAs.

