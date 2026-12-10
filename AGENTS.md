# AGENTS.md

This file provides guidance to AI agents when working with code in this repository.

## What this is

A Nix flake exposing `pulumiPackages`: Pulumi resource providers, language runtimes, and source-based (component) plugins.
It mirrors the shape of nixpkgs' own `pulumiPackages` scope, expands it toward the Pulumi registry, and keeps versions current through automation.

`docs/spec.md` is the authoritative design document and describes the system as designed.
`docs/roadmap.md` tracks non-goals, deferred work, and open follow-ups.
Read the relevant spec section before changing structure; the spec is meant to be stable, the roadmap is not.

## Commands

Note: `make` is shadowed by a zsh autoload stub in agent shells; use `command make`, or run the `nix` commands directly.

```bash
nix build .#                      # build the joined `default` environment (make build)
nix build .#<name> -L             # build one package, e.g. .#pulumi-dotnet or .#github
nix flake check -L                # build every package + every passthru test (make check)
nix build .#checks.<system>.pulumiPackages-pulumi-dotnet-genSdk   # run a single test
nix fmt                           # treefmt: nixfmt, mdformat, shellcheck, actionlint (make fmt)
nix develop                       # devshell with gh, jq, nix-update, nixfmt
nix flake update                  # bump flake inputs (make update)
./scripts/update.sh --bump <name>  # bump one package locally (needs gh auth); --list names them
```

There is no unit test framework.
"Tests" are Nix derivations in a package's `passthru.tests`, surfaced as flake checks named `pulumiPackages-<package>-<test>`.

## Architecture

`flake.nix` calls `pkgs/default.nix` to build the scope, then exposes it four ways: `overlays.default`, `packages.<system>` (flattened, plus a `symlinkJoin`ed `default`), `legacyPackages.<system>.pulumiPackages`, and `checks.<system>`.

`pkgs/default.nix` builds the scope with `makeScopeWithSplicing'` + `packagesFromDirectoryRecursive` over three directories, all merged into one flat attribute set.
Adding `pkgs/<kind>/<name>/package.nix` is all that is needed to add a package; nothing lists packages anywhere else.
The scope's `extra` injects `mkPulumiPackage` and `mkTerraformBridgeProvider` (from the `pulumi2nix` flake input), `mkComponentPackage` (local), and `testResourceSchema`/`pulumiTestHook` (`callPackage`d by path out of the `nixpkgs` input).

Three distinct package conventions live in that one flat scope:

1. **`pkgs/plugins/<name>/`** (spec §4): resource providers, exposed as `pulumiPackages.<name>`.
   Use `mkPulumiPackage` for native gen tools (`<cmdGen> schema.json --version <v>`; it asserts you pass your own `postConfigure`) and `mkTerraformBridgeProvider` for tfgen tools (`<cmdGen> schema`; the default `postConfigure` usually suffices).
   Only these are governed by `data/supported-packages.json` and the registry half of `scripts/update.sh`; a plugin without an entry there builds fine but never gets auto-updated.
   An entry is `repo_url`, `cmdGen`, `cmdRes`, plus two optional keys: `"source": "github"` reads the version from GitHub releases instead of the registry YAML (for providers not in the Pulumi registry), and `"autoUpdate": false` reports drift without opening a PR.
1. **`pkgs/languages/pulumi-<lang>/`** (spec §4a): language runtimes (`pulumi-language-<lang>`), exposed as `pulumiPackages.pulumi-<lang>`.
   Three shapes: re-exports that just `callPackage` nixpkgs' file by `nixpkgsPath` (go, nodejs, python, bun; no local pins); bespoke `buildGoModule` builds with local pins (dotnet, java, yaml); and community hosts under non-`pulumi` orgs (rust, gestalt).
1. **`pkgs/components/<name>/`** (spec §4b): source-based plugins built by `pkgs/mk-component-package.nix`, no compile step and no `mainProgram`; `$out` is the plugin source tree with `node_modules` vendored offline via `fetchYarnDeps`/`yarnConfigHook`.

## Conventions that are easy to get wrong

Nothing here reimplements what nixpkgs or `pulumi2nix` already provides.
If nixpkgs ships the file, `callPackage` it by path through `nixpkgsPath`; if a builder shape is needed, it belongs in `pulumi2nix.lib`, not in this tree.

Community language hosts (spec §4a) must name their upstream and author in a header comment and install upstream's license text to `$out/share/doc/<pname>/LICENSE`.
`meta.maintainers` is not that credit and is not set by any package here.

Two packages installing the same binary name cannot both be in the joined `packages.default`; add the loser to `joinConflicts` in `flake.nix` with a comment saying why.
Both still get built by `checks`.

Only add a `passthru.tests` entry where building the package does not prove the thing that matters (see `pulumi-dotnet`'s `genSdk` test, which is the only reason the offline-logo patch stays honest).
`testExclusions` in `flake.nix` is strictly for tests inherited from a nixpkgs re-export that fail for reasons unrelated to this flake; a locally written failing test is a bug to fix, not to list.

Where a build deviates from the obvious (sandbox network, submodules, patched codegen, `doCheck = false`), the existing packages explain why in a comment.
Match that density.

## Update automation

`.github/workflows/update.yml` calls `unmango/ci`'s `package-updates.yml` every Friday evening, Chicago time.
It runs `scripts/update.sh --list` once, then `scripts/update.sh --bump <name>` per name from a clean checkout, with the exit codes its header names.
A name is one of two kinds:

- Providers: diff each `data/supported-packages.json` entry's pinned version against the Pulumi registry YAML.
  `"autoUpdate": false` exits 1 naming the drift, so it lands in the failures issue with no PR, for packages whose `rev` is not derivable from `version`.
- Language runtimes: diff each `pkgs/languages/pulumi-*` local `version` pin against GitHub releases, reading `owner`/`repo` from the package's own `fetchFromGitHub`.
  Re-exports (no local pin) and `unstable-<date>` pins are skipped.

A release younger than `MIN_RELEASE_AGE_DAYS` (3) by its GitHub release date is left for the next run.
Both bump via `nix-update --flake <name> --version=<v> --override-filename <path>`.
Both flags are load-bearing: there is no `default.nix` to import, and `src` positions resolve into the `pulumi2nix` store path rather than this repo.
`--bump` leaves its change in the tree and never pushes: the workflow commits it as the `package-updates` App on `update/<name>` and opens or retitles the PR, requesting auto-merge when it opens one, so `main`'s `required` check gates a bump.
A bump that doesn't build (exit 3) gets a PR labelled `renovate:needs-human`; any other failure goes in the pinned "Package update failures" issue.

`.github/workflows/ci.yml` calls `unmango/ci`'s `collection-ci.yml`, which builds every check and package whose `.drv` changed on x86_64-linux and aarch64-linux, plus a weekly full build; `required` aggregates it.
`flake.nix` puts the joined `packages.default` on the exclude list of `flakeModules.ci`, from the `mangonix` input.

## Style

Markdown files put one sentence per line.
Nix is formatted by `nixfmt` via `nix fmt`; run it before committing.

## Agent skills

### Issue tracker

Issues are tracked in this repo's GitHub Issues, through the `gh` CLI.
See `docs/agents/issue-tracker.md`.

### Triage labels

The five default triage labels, each named after its role: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`.
See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: one `CONTEXT.md` and `docs/adr/` at the repo root.
See `docs/agents/domain.md`.
