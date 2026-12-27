#!/usr/bin/env bash
# Runs pana on a package and fails when its score is below a minimum.
#
#   tool/ensure_pana_score.sh packages/songbird_score
#   tool/ensure_pana_score.sh packages/songbird_score 160
#
# Without a minimum, the package has to score full marks. The score pana
# reports is the one pub.dev will show once the packages of this repository are
# released as they stand, so a drop here is a drop the world sees.
#
# pana is pointed at a copy of the package with its symlinks resolved, not at
# the package itself. Each package's analysis_options.yaml is a link to the one
# at the root of the repository; `dart pub publish` follows it and writes a real
# file into the archive, but pana copies the directory link and all, and a link
# reaching out of the copy dangles. The formatter settings are lost with it, and
# twenty perfectly good files get reported as badly formatted. Resolving the
# links first is what makes this score the one pub.dev computes from the
# uploaded archive. `--project-root` does not help; it was tried.
set -euo pipefail

package="${1:?usage: ensure_pana_score.sh <package-dir> [minimum]}"
name="$(basename "$package")"

work="$(mktemp -d)"
report="$(mktemp)"
trap 'rm -rf "$work" "$report"' EXIT

# The packages next to it are copied as well, and each copy is told to take
# the others from there instead of from pub.dev. pana resolves a package the
# way pub.dev does, against what is published, and between two releases that
# is not what the package is written against: a change that added something to
# songbird_score and used it in songbird_musicxml failed here until the next
# release. So did the commit of a release itself, which asks for versions that
# are published only after it is pushed. tool/release.sh makes every package
# ask for the released version of the others, so the packages as they stand
# here together are what pub.dev sees once they are released.
#
# Everything but the two directories that hold build output: they are large,
# they are not published, and pana has no use for them.
siblings=()
for sibling in "$(dirname "$package")"/*/; do
  sibling="$(basename "$sibling")"
  siblings+=("$sibling")
  mkdir -p "$work/$sibling"
  for entry in "$(dirname "$package")/$sibling"/* "$(dirname "$package")/$sibling"/.[!.]*; do
    [[ -e "$entry" ]] || continue
    case "$(basename "$entry")" in
      .dart_tool | build) continue ;;
    esac
    cp -rL "$entry" "$work/$sibling/"
  done
done
# By the whole path of the copy: pana works on a copy of its own, somewhere
# else, and `../songbird_score` leads nowhere from there.
for sibling in "${siblings[@]}"; do
  for pubspec in "$work"/*/pubspec.yaml; do
    sed -i.bak -E "s|^(  $sibling:).*|\\1 {path: $work/$sibling}|" "$pubspec"
    rm "$pubspec.bak"
  done
done
# A package that is to be published may not depend on a path, and the analyzer
# says so, which costs twenty points for something only this copy does. The
# copy is not what gets published, and says that too. Whether the pubspec as
# it is in the repository can be published is what `pub publish --dry-run`
# answers, the step after this one in the workflow.
if grep -q "{path: $work/" "$work/$name/pubspec.yaml"; then
  echo 'publish_to: none' >>"$work/$name/pubspec.yaml"
fi

pana --no-warning --json "$work/$name" >"$report"

granted="$(jq -r '.scores.grantedPoints' "$report")"
max="$(jq -r '.scores.maxPoints' "$report")"

# A report that holds no score is not a pass. jq prints "null" for a score
# that is not there and nothing for a report that is empty, and the comparison
# below takes neither for a number below the minimum.
if ! [[ "$granted" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ ]]; then
  echo "::error::pana reported no score for $package"
  exit 1
fi

minimum="${2:-$max}"

# Every section that left points on the table, with the explanation pana gave.
jq -r '
  .report.sections[]
  | select(.grantedPoints < .maxPoints)
  | "── \(.title): \(.grantedPoints)/\(.maxPoints)\n\(.summary)\n"
' "$report"

echo "score: $granted/$max (minimum $minimum)"

if ((granted < minimum)); then
  echo "::error::$package scored $granted, below the minimum of $minimum"
  exit 1
fi
