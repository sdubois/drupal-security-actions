# Versioning policy

- `v1` is a moving major-version ref and receives backward-compatible fixes.
- Breaking changes require a new `v2` reusable-workflow ref.
- Every release has an immutable semantic version tag such as `v1.0.0`.
- The moving `v1` ref is updated only after local and GitHub Actions validation
  succeeds for the immutable release commit.

Callers that want compatible fixes automatically should use `@v1`. Callers
that require a permanently fixed source revision may use an immutable release
tag or commit SHA.
