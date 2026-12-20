# Input: normalized Composer audit records
# Output: every outstanding Drupal advisory as dispatcher-shaped entries.
[.[] | select((.packageName | type) == "string" and (.packageName | test("^drupal/[a-z0-9][a-z0-9_.-]*$"))) |
  . as $record |
  ([$record | .. | strings | scan("(?i)\\bSA-(?:CORE|CONTRIB)-[0-9]{4}-[0-9]{3,}\\b") | ascii_upcase] | first) as $id |
  select($id != null) |
  {advisory_id: $id, title: (($record.title // "Security advisory") | tostring),
   url: ("https://www.drupal.org/" + ($id | ascii_downcase)), composer_package: $record.packageName}] |
  unique_by([.advisory_id, .composer_package])
