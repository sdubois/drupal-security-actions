if (.advisories | type) == "array" then
  .advisories
elif (.advisories | type) == "object" then
  [.advisories | to_entries[] as $package |
    $package.value[] |
    . + {packageName: (.packageName // $package.key)}]
else
  []
end

