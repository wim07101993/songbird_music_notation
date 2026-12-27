#!/usr/bin/env bash
# Releases a new version of one or more packages.
#
#   tool/release.sh 0.1.2                      # all four packages
#   tool/release.sh 0.2.0 songbird_score songbird_musicxml
#   tool/release.sh 0.1.2 --yes                # do not ask before pushing
#
# Write each package's `## <version>` section in its CHANGELOG.md first; the
# script refuses to release without one. Those changelog edits are the only
# changes it lets the working tree have. It also refuses to release a package
# without one it depends on that has changed since that one's own last release.
#
# The script sets the version in each pubspec, makes everything in the
# workspace that depends on a released package ask for that version of it,
# commits, tags each package `<package>-v<version>`, checks that pub.dev would
# take every package, and only then pushes: the commit first, then the tags
# one at a time. That last part is the reason this script exists: GitHub sends
# no push event, and so starts no workflow, when more than three tags arrive
# in one push. Pushing the tags of a release together silently publishes
# nothing.
#
# Everything up to the push happens locally and is undone if a check fails,
# so a failed run leaves the changelog edits and nothing else behind.
set -euo pipefail

cd "$(dirname "$0")/.."

# In dependency order, so that a package's tag is pushed after the tags of the
# packages it depends on.
all_packages=(songbird_score songbird_smufl songbird_musicxml songbird_music_notation)

fail() {
  echo "error: $*" >&2
  exit 1
}

version=''
packages=()
assume_yes=false
for arg in "$@"; do
  case "$arg" in
    --yes | -y) assume_yes=true ;;
    -*) fail "unknown option $arg" ;;
    *)
      if [[ -z "$version" ]]; then version="$arg"; else packages+=("$arg"); fi
      ;;
  esac
done
[[ -n "$version" ]] || fail "usage: tool/release.sh <version> [package...] [--yes]"
((${#packages[@]})) || packages=("${all_packages[@]}")

# The pattern the publish workflow's tag filter accepts.
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]*)?$ ]] ||
  fail "$version is not a version like 1.2.3 or 1.2.3-dev.1"

for package in "${packages[@]}"; do
  [[ " ${all_packages[*]} " == *" $package "* ]] ||
    fail "$package is not one of: ${all_packages[*]}"
done

tags=()
for package in "${packages[@]}"; do tags+=("$package-v$version"); done

# ------------------------------------------------------------ preconditions

echo "Checking the repository..."

[[ "$(git branch --show-current)" == main ]] || fail "not on main"

git fetch --quiet --tags origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] ||
  fail "main is not the same as origin/main; pull or push first"

# Only the changelogs of the packages being released may be changed.
allowed=()
for package in "${packages[@]}"; do allowed+=("packages/$package/CHANGELOG.md"); done
while IFS= read -r line; do
  path="${line:3}"
  [[ " ${allowed[*]} " == *" $path "* && "${line:0:2}" != '??' ]] ||
    fail "the working tree has changes other than changelogs: $path"
done < <(git status --porcelain --untracked-files=no)

for tag in "${tags[@]}"; do
  ! git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null ||
    fail "tag $tag already exists locally"
  [[ -z "$(git ls-remote --tags origin "refs/tags/$tag")" ]] ||
    fail "tag $tag already exists on origin"
done

echo "Checking the packages..."

for package in "${packages[@]}"; do
  dir="packages/$package"

  # The same extraction the workflow makes the GitHub release notes from.
  notes="$(awk -v version="$version" '
    $0 ~ "^## " { if (found) exit; found = ($2 == version); next }
    found
  ' "$dir/CHANGELOG.md")"
  [[ -n "${notes//[[:space:]]/}" ]] ||
    fail "$dir/CHANGELOG.md has no notes under '## $version'"

  published="$(curl --silent --fail "https://pub.dev/api/packages/$package" |
    jq -r '.versions[].version')" ||
    fail "could not ask pub.dev which versions of $package exist"
  ! grep -qxF "$version" <<<"$published" ||
    fail "$package $version is already on pub.dev"

  # A package that is left out of this release is used as pub.dev has it. If
  # it has changed since, this package may call what only the repository has,
  # and is then published unable to compile against what it asks for. Nothing
  # else notices: the pub score check takes each package's siblings from the
  # repository.
  for sibling in "${all_packages[@]}"; do
    [[ " ${packages[*]} " != *" $sibling "* ]] || continue
    awk -v name="$sibling" '
      /^[^ #]/ { listed = ($0 ~ /^dependencies:/) }
      listed && $0 ~ "^  " name ":" { found = 1 }
      END { exit !found }
    ' "$dir/pubspec.yaml" || continue
    last_release="$sibling-v$(sed -n 's/^version: *//p' "packages/$sibling/pubspec.yaml")"
    # What a package that uses it gets from it: its code, and what it ships
    # beside its code, as songbird_smufl does its font.
    git diff --quiet "refs/tags/$last_release" HEAD -- \
      "packages/$sibling/lib" "packages/$sibling/assets" ||
      fail "$package depends on $sibling, which has changed since $last_release: release it as well"
  done
done

# ------------------------------------------------------- local release commit

pubspecs=()
for package in "${packages[@]}"; do pubspecs+=("packages/$package/pubspec.yaml"); done

# Every pubspec that can name one of the packages as a dependency: a package
# that is not released here may still depend on one that is.
workspace_pubspecs=(example/pubspec.yaml)
for package in "${all_packages[@]}"; do
  workspace_pubspecs+=("packages/$package/pubspec.yaml")
done

# Until the push, a failure takes back the version bump, the commit and the
# tags, keeping the changelog edits.
release_commit=''
undo() {
  echo "Undoing the local release." >&2
  for tag in "${tags[@]}"; do git tag -d "$tag" >/dev/null 2>&1 || true; done
  if [[ -n "$release_commit" && "$(git rev-parse HEAD)" == "$release_commit" ]]; then
    git reset --quiet --soft HEAD~1
  fi
  git restore --quiet --staged -- "${allowed[@]}" "${workspace_pubspecs[@]}"
  git restore --quiet -- "${workspace_pubspecs[@]}"
}
trap undo EXIT

echo "Setting the version to $version..."

for pubspec in "${pubspecs[@]}"; do
  sed -i.bak "s/^version: .*/version: $version/" "$pubspec"
  rm "$pubspec.bak"
done

# What depends on a released package asks for this version of it. The packages
# of the workspace are resolved together, so a bound the new version falls
# outside of, `^0.1.0` when 0.2.0 is released, stops `pub get` right here. And
# a bound left reaching back to a version without what the dependent now calls
# is one pub.dev tries, finds broken, and marks the dependent down for.
for package in "${packages[@]}"; do
  for pubspec in "${workspace_pubspecs[@]}"; do
    sed -i.bak -E "s/^(  $package: ).*/\\1^$version/" "$pubspec"
    rm "$pubspec.bak"
  done
done
flutter pub get >/dev/null

git add -- "${allowed[@]}" "${workspace_pubspecs[@]}"
if ((${#packages[@]} == ${#all_packages[@]})); then
  message="release: $version for all four packages"
else
  message="release: $version for ${packages[*]}"
fi
git commit --quiet -m "$message"
release_commit="$(git rev-parse HEAD)"

for package in "${packages[@]}"; do
  git tag -a "$package-v$version" -m "$package $version"
done

echo "Checking that pub.dev would take each package..."

for package in "${packages[@]}"; do
  if ! output="$(cd "packages/$package" && flutter pub publish --dry-run 2>&1)"; then
    echo "$output" >&2
    fail "$package does not pass 'pub publish --dry-run'"
  fi
done

# --------------------------------------------------------------------- push

echo
echo "Ready to push to origin:"
echo "  main  $(git log --oneline -1)"
for tag in "${tags[@]}"; do echo "  tag   $tag"; done

if ! $assume_yes; then
  read -r -p "Push? [y/N] " answer
  [[ "$answer" == [yY] ]] || fail "not pushed"
fi

git push --quiet origin main
# From here on the commit is public: a failure must not rewrite it.
trap - EXIT

# One tag per push. See the top of this file.
for tag in "${tags[@]}"; do
  git push --quiet origin "refs/tags/$tag"
  echo "Pushed $tag"
done

echo
echo "Released $version. Follow the publish runs with:"
echo "  gh run list --workflow publish.yaml"
