#!/usr/bin/env bash
set -euo pipefail

mode=${1:?usage: validate-advisories.sh payload|affected FILE}
file=${2:?usage: validate-advisories.sh payload|affected FILE}

common='(.advisory_id | type == "string") and
  (.title | type == "string") and
  (.url | type == "string")'

case "$mode" in
  payload)
    jq -e "type == \"array\" and all(.[];
      $common and
      (
        ((.advisory_id | test(\"^SA-(CORE|CONTRIB)-[0-9]{4}-[0-9]{3,}$\")) and
         (.url == (\"https://www.drupal.org/\" + (.advisory_id | ascii_downcase))) and
         (.composer_package | type == \"string\") and
         (.composer_package | test(\"^drupal/[a-z0-9][a-z0-9_.-]*$\"))) or
        ((.advisory_id | test(\"^PSA-[0-9]{4}-[0-9]{2}-[0-9]{2}$\")) and
         .kind == \"psa\" and .project_type == \"psa\" and
         .composer_package == \"\" and .project_name == \"\" and
         (.url == (\"https://www.drupal.org/\" + (.advisory_id | ascii_downcase))))
      ))" "$file" >/dev/null
    ;;
  affected)
    jq -e "type == \"array\" and length > 0 and all(.[];
      $common and
      (.advisory_id | test(\"^SA-(CORE|CONTRIB)-[0-9]{4}-[0-9]{3,}$\")) and
      (.url == (\"https://www.drupal.org/\" + (.advisory_id | ascii_downcase))) and
      (.composer_package | type == \"string\") and
      (.composer_package | test(\"^drupal/[a-z0-9][a-z0-9_.-]*$\")))" "$file" >/dev/null
    ;;
  *)
    echo "unknown validation mode: $mode" >&2
    exit 2
    ;;
esac

