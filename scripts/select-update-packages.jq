# Input: {batch: [affected advisories], audit: [normalized Composer audit records]}
# Output: the Drupal packages to update, one per line. Every flagged Drupal
# package is included, so each run carries all outstanding Drupal updates.
[(.batch[].composer_package), (.audit[].packageName)] |
  map(select(type == "string" and test("^drupal/[a-z0-9][a-z0-9_.-]*$"))) |
  unique | .[]
