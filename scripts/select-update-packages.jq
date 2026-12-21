# Input: {batch: [affected advisories], audit: [normalized Composer audit records], scope: "drupal" or "all"}
# Output: the packages to update, one per line. Every flagged Drupal package is
# included, so each run carries all outstanding Drupal updates; scope "all" adds
# every other flagged package.
(if .scope == "all" then "^[a-z0-9]([_.-]?[a-z0-9]+)*/[a-z0-9](([_.]|-{1,2})?[a-z0-9]+)*$"
 else "^drupal/[a-z0-9][a-z0-9_.-]*$" end) as $name |
[(.batch[].composer_package), (.audit[].packageName)] |
  map(select(type == "string" and test($name))) |
  unique | .[]
