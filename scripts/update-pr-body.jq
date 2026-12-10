# Input: {batch: [affected advisories], before: [audit records], after: [audit records]}
# Output: the rolling pull request body as Markdown.
def drupal: (.packageName // "") | startswith("drupal/");
def key: "\(.packageName) \(.advisoryId)";
def item: "- **\(.advisoryId)** `\(.packageName)`: \(.title // "Security advisory")" +
  (if (.link | type) == "string" then " - \(.link)" else "" end);
def section($heading; $items): if ($items | length) > 0 then "\n## \($heading)\n\n" + ($items | sort_by(.packageName, .advisoryId) | map(item) | join("\n")) + "\n" else "" end;
(.after | map(key)) as $remaining |
(.before | map(select(drupal and (key as $k | $remaining | index($k) | not)))) as $fixed |
(.before | map(.packageName)) as $audited |
(.batch | map(select(.composer_package as $p | $audited | index($p) | not))) as $requested |
"Updates every Drupal package that has a security advisory. This pull request is rebuilt from the base branch whenever a new advisory arrives, so it always contains every outstanding Drupal security update and merges cleanly. Commits pushed to this branch are replaced on the next rebuild.\n" +
section("Fixed by this update"; $fixed) +
(if ($requested | length) > 0 then "\n## Updated for the latest dispatch\n\nThe Composer audit data did not list these advisories yet, so their packages were updated without confirmation.\n\n" +
  ($requested | map("- **\(.advisory_id)** `\(.composer_package)`: \(.title) - \(.url)") | join("\n")) + "\n" else "" end) +
section("Still affected after updating"; .after | map(select(drupal))) +
(if (.after | map(select(drupal)) | length) > 0 then "\nNo installable release fixes these yet, or a version constraint in composer.json prevents the update.\n" else "" end) +
section("Other Composer advisories (not updated by this workflow)"; .after | map(select(drupal | not)))
