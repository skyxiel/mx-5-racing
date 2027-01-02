#!/usr/bin/env bash
# Compares the physics of the working copy with another version (package 2.2, ADR-322). Needs .NET 10, takes about a minute.
#   bash tools/physics_compare/compare.sh [commit or branch, default origin/unfinished2] [cars for the speed test, default cup_2026]
# 13 cars x 9 cases of random driving (damage, rain, gravel, spool, four-wheel drive, test loads), all diagnostics hashed each tick.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd); ref=${1:-origin/unfinished2}; cars=${2:-cup_2026}
tmp=$(mktemp -d); trap 'git -C "$here" worktree remove --force "$tmp/old" >/dev/null 2>&1; rm -rf "$tmp"' EXIT
git -C "$here" worktree add -q --detach "$tmp/old" "$ref"
mkdir "$tmp/tool"; cp "$here"/tools/physics_compare/{Program.cs,physics_compare.csproj} "$tmp/tool/"
for v in old new; do
  root=$here; [ $v = old ] && root=$tmp/old
  dotnet build "$root/sim" -c Release --nologo -v q -o "$tmp/sim_$v" >/dev/null
  dotnet build "$tmp/tool/physics_compare.csproj" -c Release --nologo -v q -p:SimDll="$tmp/sim_$v/Mx5.Sim.dll" -p:BaseIntermediateOutputPath="$tmp/obj_$v/" -o "$tmp/$v" >/dev/null
  "$tmp/$v/physics_compare" hash "$root" > "$tmp/$v.hash"
  "$tmp/$v/physics_compare" spec "$root" > "$tmp/$v.spec"
done
echo "car values: $(cmp -s "$tmp/old.spec" "$tmp/new.spec" && echo identical || echo DIFFERENT)"
echo "runs identical: $(comm -12 <(sort "$tmp/old.hash") <(sort "$tmp/new.hash") | wc -l) of $(wc -l < "$tmp/old.hash")"
diff "$tmp/old.hash" "$tmp/new.hash" | head -6 || true
echo "microseconds per substep, two rounds (run nothing else meanwhile):"
for _ in 1 2; do for v in old new; do root=$here; [ $v = old ] && root=$tmp/old; "$tmp/$v/physics_compare" speed "$root" $cars | sed "s/^/$v /"; done; done
