#!/bin/sh
set -e
cd "$(dirname "$0")"
luacheck .
ast-grep scan
find . -name '*.lua' -not -path '*/Libs/*' -not -path './build/*' -exec wc -l {} + | awk -v cap=1000 -v freeze=file-length-freeze.txt '
  BEGIN { while ((getline line < freeze) > 0) { split(line, f, " "); limit["./" f[1]] = f[2] } }
  $2 != "total" { max = ($2 in limit) ? limit[$2] : cap
    if ($1 > max) { printf "%s has %d lines; the limit is %d. Split it by responsibility.\n", $2, $1, max; bad = 1 } }
  END { exit bad }'
command -v lua >/dev/null || { echo "lua is missing; the perf checks need Lua 5.5: brew install lua"; exit 1; }
lua_version=$(lua -e 'io.write(_VERSION)')
if [ "$lua_version" != "Lua 5.5" ]; then
  echo "The perf checks need Lua 5.5, the version their byte budgets are measured on; lua on PATH is $lua_version. Install it with brew install lua, or put a Lua 5.5 first on PATH."; exit 1
fi
lua test/perf/bench.lua --check
lua test/perf/range_cases.lua
assets=CrosshairsPlus/Assets
arrow_last=$(sed -n 's/^ *for i = 0, \([0-9]*\) do$/\1/p' CrosshairsPlus/Settings/ArrowsTab.lua)
arrows=$(find "$assets" -name 'Arrow[0-9]*.tga' | wc -l | tr -d ' ')
circle_keys=$(sed -n 's/^ *\(Circle[0-9]*\) = "Circle [0-9]*",$/\1/p' CrosshairsPlus/Settings/CircleTab.lua)
circles=$(find "$assets" -name 'Circle[0-9]*.tga' | wc -l | tr -d ' ')
bad=0
for link in $(grep -oE '\[[A-Za-z_]+\]\(\.\./\.\./[^)#]+#L[0-9]+\)' docs/features/*.md); do
  doc=${link%%:*}; rest=${link#*:}
  name=$(echo "$rest" | sed -E 's/^\[([^]]*)\].*/\1/')
  file=$(echo "$rest" | sed -E 's/.*\(\.\.\/\.\.\/([^#]*)#L.*/\1/')
  line=$(echo "$rest" | sed -E 's/.*#L([0-9]+)\)$/\1/')
  sed -n "${line}p" "$file" 2>/dev/null | grep -q "$name" || { echo "$doc links [$name] to $file line $line, which does not mention $name. Point it at the line that defines $name."; bad=1; }
done
if [ "$((arrow_last + 1))" != "$arrows" ]; then
  echo "Settings/ArrowsTab.lua lists arrow0..arrow$arrow_last but $assets has $arrows Arrow*.tga. Make the loop end at $((arrows - 1))."; bad=1
fi
i=0
while [ "$i" -lt "$arrows" ]; do
  [ -f "$assets/Arrow$i.tga" ] || { echo "$assets/Arrow$i.tga is missing; arrow textures must be numbered 0..$((arrows - 1)) with no gap."; bad=1; }
  i=$((i + 1))
done
if [ "$(echo "$circle_keys" | grep -c .)" != "$circles" ]; then
  echo "Settings/CircleTab.lua lists $(echo "$circle_keys" | grep -c .) circle styles but $assets has $circles Circle<N>.tga. Make its values and sorting list exactly the assets."; bad=1
fi
for key in $circle_keys; do
  [ -f "$assets/$key.tga" ] || { echo "Settings/CircleTab.lua lists $key but $assets/$key.tga is missing."; bad=1; }
done
for doc in README.md MARKETING.md; do
  for kind in arrow circle; do
    if [ "$kind" = arrow ]; then want=$arrows; else want=$circles; fi
    for n in $(grep -oiE "[0-9]+ $kind" "$doc" | cut -d' ' -f1); do
      [ "$n" = "$want" ] || { echo "$doc says $n $kind styles; $assets has $want. Update the count."; bad=1; }
    done
  done
done
exit $bad
