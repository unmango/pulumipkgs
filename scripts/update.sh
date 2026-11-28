#!/usr/bin/env bash
# Update automation (docs/spec.md §5, §5a), run by unmango/ci's package-updates.yml:
#   update.sh --list         every candidate package, one per line
#   update.sh --bump <name>  bump one package to its latest upstream release
# --bump exits 0 when current or bumped, the title last on stdout; 3 when the bump doesn't build; 1 otherwise.
set -uo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$repo_root" || exit 1

allowlist=data/supported-packages.json
registry_base="https://raw.githubusercontent.com/pulumi/registry/master/themes/default/data/registry/packages"

die() {
  echo "$1" >&2
  exit 1
}

# Extracts the first `<attr> = "<value>";` assignment from a nix file.
pin() { sed -n 's/^[[:space:]]*'"$1"' = "\(.*\)";/\1/p' "$2" | head -n1; }

# Latest release tag of a GitHub <owner>/<repo>, without the leading v.
latest_release() { gh api "repos/$1/releases/latest" --jq '.tag_name' 2>/dev/null | sed 's/^v//'; }

# Whether <owner>/<repo>'s release of <version> is younger than MIN_RELEASE_AGE_DAYS; false when the date is unreadable.
too_young() {
  local days=${MIN_RELEASE_AGE_DAYS:-0} published
  ((days > 0)) && [[ -n "$1" ]] || return 1
  published=$(gh api "repos/$1/releases/tags/v$2" --jq .published_at 2>/dev/null ||
    gh api "repos/$1/releases/tags/$2" --jq .published_at 2>/dev/null) || return 1
  (($(date +%s) - $(date -d "$published" +%s) < days * 86400))
}

list() {
  jq -r 'keys[]' "$allowlist"
  for dir in pkgs/languages/pulumi-*/; do basename "$dir"; done
}

bump() {
  local name=$1 package_nix url slug='' owner repo latest pinned auto_update=true
  if jq -e --arg n "$name" 'has($n)' "$allowlist" >/dev/null; then
    package_nix="pkgs/plugins/$name/package.nix"
    [[ -f "$package_nix" ]] || die "$package_nix does not exist"

    url=$(jq -r --arg n "$name" '.[$n].repo_url // ""' "$allowlist")
    [[ "$url" != https://github.com/* ]] || slug=${url#https://github.com/}
    if [[ $(jq -r --arg n "$name" '.[$n].source // "registry"' "$allowlist") == github ]]; then
      [[ -n "$slug" ]] || die "\"source\": \"github\" needs a github.com repo_url, got \"$url\""
      latest=$(latest_release "$slug")
    else
      latest=$(curl -fsSL "$registry_base/$name.yaml" | sed -n 's/^version:[[:space:]]*v\{0,1\}//p' | head -n1)
    fi

    # `!= false` because jq's `// true` treats explicit false as absent.
    auto_update=$(jq -r --arg n "$name" '.[$n].autoUpdate != false' "$allowlist")
  elif [[ -f "pkgs/languages/$name/package.nix" ]]; then
    package_nix="pkgs/languages/$name/package.nix"
    pinned=$(pin version "$package_nix")
    [[ -n "$pinned" ]] || { echo "re-export, no local pin"; return; }
    # Picking a new commit for a source with no releases is a person's call.
    [[ "$pinned" != unstable-* ]] || { echo "unstable pin ($pinned)"; return; }

    # Community hosts aren't under the pulumi org.
    owner=$(pin owner "$package_nix")
    repo=$(pin repo "$package_nix")
    slug="${owner:-pulumi}/${repo:-$name}"
    latest=$(latest_release "$slug")
  else
    die "unknown package $name"
  fi

  [[ -n "$latest" ]] || die "could not read the latest upstream version"
  pinned=$(pin version "$package_nix")
  [[ -n "$pinned" ]] || die "could not parse the pinned version from $package_nix"
  [[ "$latest" != "$pinned" ]] || { echo "up to date ($pinned)"; return; }
  if too_young "$slug" "$latest"; then
    echo "$latest is younger than $MIN_RELEASE_AGE_DAYS days"
    return
  fi
  # Its `rev` isn't derivable from `version`.
  [[ "$auto_update" == true ]] || die "needs a manual bump ($pinned -> $latest)"

  # --override-filename: `src` positions resolve into pulumi2nix's store path, which nix-update rejects.
  nix-update --flake "$name" --version="$latest" --override-filename "$package_nix" >&2 ||
    die "nix-update failed ($pinned -> $latest)"
  sed -i -E "s#^\| \`$name\` \|[^|]*\|#| \`$name\` | $latest |#" README.md

  nix build --no-link -L ".#$name" >&2 || { echo "build failed ($pinned -> $latest)" >&2; exit 3; }
  echo "$name: $pinned -> $latest"
}

case "${1:-}" in
--list) list ;;
--bump)
  [[ $# -eq 2 ]] || die "usage: $0 --bump <name>"
  bump "$2"
  ;;
*) die "usage: $0 --list | --bump <name>" ;;
esac
