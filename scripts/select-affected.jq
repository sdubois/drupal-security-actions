[.installed[] as $advisory |
  select(any(.audit[];
    .packageName == $advisory.composer_package and
    any(.. | strings;
      ascii_downcase | contains($advisory.advisory_id | ascii_downcase)
    )
  )) |
  $advisory]

