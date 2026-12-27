# Dev Tools

Use this reference when managing language runtimes, CLIs, tool versions, registry entries, backends, or migration from asdf.

## Common Commands

```bash
mise use node@22          # install and write local mise.toml
mise use -g node@22       # install and write global config
mise install              # install all tools in active config
mise install node@22      # install one tool version without changing config
mise exec -- node -v      # run with active mise environment
mise x python@3.12 -- python script.py
mise ls --current
mise ls-remote node
mise latest node@22
mise generate tool-stub ./bin/gh --url https://example.com/gh.tar.gz
```

`mise use` is usually the best user-facing command because it installs, activates for the current directory, and updates config.

## Tool Config

```toml
[tools]
node = "22"
python = "3.12"
ruby = "latest"
"pipx:ruff" = { version = "latest", depends = ["python"] }
```

Use object form for install options:

```toml
[tools]
node = { version = "22", postinstall = "corepack enable", install_env = { CFLAGS = "-O2" } }
aws-cli = { version = "latest", symlink_bins = true }
"npm:prettier" = { version = "latest", allow_builds = ["esbuild"] }
```

`install_env` applies during download, install, and that tool's `postinstall`. `mise use --tool-option k=v <tool>` sets an option from the CLI.

Since 2026.10.14 an option the backend does not read is an **install error** (`cargo:eza: option 'asset_pattern' is not used by the cargo backend`), including keys under `platforms`, for cargo, conda, gem, github/gitlab/forgejo, go, http, npm, packslip, pipx, s3, spinel, and spm. Since 2026.11.14 core tools (`node`, `python`, …) and `dotnet:` warn about an unread option instead (the tool still installs; the option has no effect), and the message suggests a close name (`hint: Did you mean 'asset_pattern'?`). aqua (other keys are recipe vars), asdf, vfox, and plugin backends are not checked; commands that do not install (`mise ls`, the shell hook) never report it. Fix the spelling or remove the key; `mise config explain` helps.

Per-tool release-age policy overrides the global setting:

```toml
[settings]
minimum_release_age = "7d"

[tools.trivy]
version = "latest"
minimum_release_age = "1d"
```

`depends` controls install ordering for tools in the current config; it does not add hook-time PATH entries for vfox plugin hooks.

Use `os` restrictions for platform-specific tools:

```toml
[tools]
mytool = { version = "latest", os = ["linux/x64", "macos/arm64"] }
```

`os = "unix"` matches every platform except Windows.

## Backends

Prefer registry names when available:

```bash
mise use aws-cli
```

Use full backend names when a registry alias does not exist:

```toml
[tools]
"aqua:hashicorp/terraform" = "1.8"
"github:cli/cli" = "latest"
"npm:prettier" = "latest"
"pipx:black" = "latest"
"cargo:cargo-edit" = "latest"
```

Backend preference order:

1. `packslip` — Tier 1 and stable. Preferred when the publisher ships signed release manifests; verifies signer and artifact digests with no plugin and no separate package manager.
2. `aqua` — curated registry metadata, SLSA verification, per-version logic.
3. `github` / `gitlab` — release-based CLIs not in aqua.
4. Language package backends (`npm`, `pipx`, `cargo`, `go`, `gem`, `spm`, …) for ecosystem tools.
5. asdf or vfox plugins, only when no backend can model the tool.

**`ubi:` was removed in 2026.11.15** (deprecated since 2026.4.0). A config, lockfile, or command naming a `ubi:` tool fails with an error naming the replacement (`mise ls`/`mise env` skip it with a warning). Migrate `ubi:owner/repo` to `github:owner/repo` (`gitlab:` or `http:` for other hosts), mapping options per the [ubi migration guide](https://mise.jdx.dev/dev-tools/backends/ubi.html), then `mise lock`; delete the old `installs/ubi-owner-repo` directory by hand. For a registry tool (`gh = "2"`) whose `mise.lock` still records `ubi:`, delete those lock entries and run `mise install --force <tool>` (then `mise prune <tool>`), since the old install sits in the same directory.

```toml
[tools]
"packslip:github.com/jdx/hk" = "latest"
```

`packslip:` takes a host and path without `https://`; GitHub may be abbreviated (`packslip:jdx/hk`). Releases can carry version-matched completions, man pages, and agent skills (`mise skills sync`, or `skills.auto_sync = true`, links them into the project; since 2026.11.0 an unset `skills.dir` uses an existing `.agents/skills`, else an existing `.claude/skills`, else creates `.agents/skills` with `.claude/skills` symlinked to it — the same rule under `~` for `--global`, which since 2026.12.20 also adds a missing `~/.claude/skills` link when `~/.agents/skills` already exists, and with auto-sync `mise use -g` links global tools' skills there; since 2026.12.4 `skills.dirs` / `skills.global_dirs` list several directories, replacing `skills.dir` — see [Agent Skills](#agent-skills)). A vendor that signs with a private Sigstore instance needs `trusted_root = "/etc/acme/sigstore/trusted_root.json"` (2026.12.6; absolute or `~/` path; in safe mode honored only from global/system config). mise remembers accepted signers; inspect with `mise packslip pins` and reset one with `mise packslip forget <project>` only after confirming the publisher announced the change.

By default any workflow of the repository may sign a GitHub release. Pin the signing workflow on tags with `workflow` (a file name, or a list when the project moved its release workflow); it cannot be combined with `pubkey`, `identity`, `identity_prefix`, or `issuer`:

```toml
[tools]
"packslip:github.com/aubepkg/aube" = { version = "latest", workflow = ["release-plz.yml", "release.yml"] }
```

The experimental `pkgx:` backend was removed in mise 2026.9.13; move those tools to `packslip`, `aqua`, or `github`. The experimental `spinel:` backend (2026.10.2) compiles a Ruby CLI from GitHub source into a native binary and needs the `spinel` compiler and a C compiler; since 2026.10.5 its installs require `experimental = true`. It may be removed, so avoid it for team config.

### Nix Tools, Flakes, And Native Libraries

Experimental (2026.12.15, `experimental = true`; Linux and macOS). No Nix installation, daemon, or root is needed: mise fetches signed objects from the public Nix cache into a private store of its own. `nix:` tools exist for Linux x64 and Apple Silicon only; flakes also work on Linux arm64 and Intel macOS, and need Bubblewrap (`bwrap`) on Linux.

```bash
mise use nix:jq                      # a nixpkgs tool; no --system/--shared installs
mise nix dev '.#ci' -- jq --version  # one command in a local flake's dev shell (sandboxed: no network, shellHook skipped)
mise nix build -o result             # build a flake package; also `mise nix run`, `mise nix eval`
mise x --flake -- make test          # add the flake's dev shell to mise's own environment; also `mise run`, `mise env`
mise x --flake=.#ci -- make test     # a named shell needs the `=`; `--flake .#ci` is rejected (2026.12.17)
mise nix lock [--check]              # create or complete flake.lock (2026.12.18); then `git add flake.lock`
mise nix update [nixpkgs]            # move all or the named inputs (2026.12.18); preview with `mise -n nix update`
mise nix store gc --dry-run          # also status, repair, setup, teardown
```

To make the dev shell part of the project's environment, select it in the project's `mise.toml` (2026.12.19; ignored in global and system config), then `mise trust` and `mise install`:

```toml
[flake]
shell = "default"   # or "ci", "./nix", "./nix#ci"; false turns off a parent's selection
```

- `mise activate`, `mise exec`, `mise run`, and `mise env` then use it without a flag. A prompt never evaluates or builds: it applies the shell as last prepared, and asks for `mise install` when the flake changed.
- Project `[tools]`, `[env]`, and a task's own variables win over a `[flake]` shell; the shell wins over global tools. Its `shellHook` does not run. Sandboxed commands and tasks run without the shell, with a warning.
- `mise shell --flake[=REF]`, `--no-flake`, and `--unset --flake` choose per terminal through `MISE_FLAKE`; `--flake`/`--no-flake` on a command win over that.
- A task's `sources` do not notice a changed shell: add `flake.nix` and `flake.lock` if its outputs depend on it.

- `nix.prefer = true` picks the `nix:` backend for registry tools that offer one (`jq`, `fd`, `fzf`, `just`, … on linux-x64 and macos-arm64); an explicit backend or a lockfile entry still wins.
- `nix:` tools come only from `cache.nixos.org`; unfree, broken, or insecure packages are refused, and `NIXPKGS_ALLOW_UNFREE` is ignored. Use another backend, or allow an unfree package by name in the project's flake (`config.allowUnfreePredicate`), where mise builds it locally if needed.
- One nixpkgs revision can give a package different versions per platform (`nix:openjdk` on Linux and macOS). Since 2026.12.20 `mise lock` locks the platforms that have the entry's version and warns about the rest, where the tool does not install from that lockfile (before, it failed and wrote nothing). A new entry takes the version of the platform that runs `mise lock`.
- A flake must be trusted. What the cache lacks is built in a sandbox (Bubblewrap / Seatbelt); `--no-build` or `nix.local_builds = false` fails instead. `flake.lock` and `mise.lock` stay separate, and activation loads a flake only when `[flake]` or `MISE_FLAKE` selects one. In a Git repository a flake sees only files in the index, so `git add` new ones. `mise nix build` outputs without `-o` are removed after 7 unused days (2026.12.16; `MISE_NIX_AUTO_GC=0` keeps them).
- With `--flake`, the shell's variables and `PATH` win over tools and `[env]`. Its `shellHook` runs only with `mise x --flake --hook`, on the host with the user's permissions. Since 2026.12.17 trusting the project is enough, `mise x` itself trusts a project that has a mise config, and mise does not ask again when the hook changes (only paranoid `config` asks to approve its text). So read the flake and its hook first, and pass `--hook` only when the user agrees.
- `mise nix store setup` creates a real `/nix/store` through `sudo` (an APFS volume on macOS) and sets `nix.system_store`; it is optional, so run it only when the user asks. `teardown` deletes the store.

`[packages]` declares native libraries (headers, `pkg-config`, CMake) for a project or a task, on Unix, from Conda by default. Commands on `PATH` still belong in `[tools]`, and machine-wide packages in `[bootstrap.packages]`:

```toml
[settings]
experimental = true
lockfile = true

[packages]
zlib = "*"
"conda:openssl" = ">=3"

[tasks.test.packages]
sqlite = "*"
```

```bash
mise pkg add openssl zlib        # alias of `mise packages`; --task <name>, --dry-run; also remove, upgrade, ls, why
mise lock && mise install --locked
mise exec -- pkg-config --modversion zlib
```

A group resolves as one solution from one provider: with `nix:`, prefix every package. Conda archives that need prefix relocation, package hooks, or a Python environment are rejected. Recording packages moves the lockfile to version 7, which older mise cannot read, so update everyone first.

### GitHub Asset Selection

```toml
[tools]
"github:oxc-project/oxc" = { version = "apps_v1.69.0", matching = "oxlint", rename_exe = "oxlint" }
```

- `matching` narrows candidates by case-sensitive substring while keeping platform autodetection; `matching_regex` does the same with a regex. Both are ignored (silently) when `asset_pattern` is set, because that replaces autodetection entirely.
- `additional_asset_patterns` overlays supplemental archives onto the primary asset's install directory.
- `github_attestations = false` disables attestation verification, which removes the check that the asset was built by the expected workflow. Use it only for a tool whose releases have no attestations, and never to silence a failing verification without finding out why. `version_order = "semver"` changes tag ordering; since 2026.11.11 `version_order = "published_at"` (github, gitlab, forgejo) sorts by release date, so `latest` is the most recently published release even when its version number is lower. Since 2026.12.7 installed versions follow that order too, so after `mise upgrade` the newer release is the one that runs (`current`, `exec`, the `latest` link) while the old one is still installed; a version installed earlier gets its date the next time mise lists the tool's releases (e.g. `mise upgrade --dry-run`).
- `attestations_since = "1.2.0"` (2026.12.3; GitHub only, a full semver in quotes) makes a missing attestation fail `mise install` from that version on (every asset, `additional_asset_patterns` included; `mise lock` warns and skips the platform). Earlier and non-numeric versions are unaffected; it does nothing when `github_attestations` is off.
- `version_regex` (2026.10.20) lists only release tags matching the pattern (unanchored, so use `^…$`), e.g. to skip data-only releases: `"github:owner/tool" = { version = "latest", prerelease = true, version_regex = '^(v\d+\.\d+\.\d+|nightly)$' }`. It only filters (`v1.2.3` is still listed as `1.2.3`); with `version_prefix`, a tag must satisfy both.
- `workflow = "build.yml"` (2026.12.17, experimental; needs a GitHub token even for public repos) installs from the artifacts of successful Actions runs instead of releases. Versions are run number and commit (`6789-24fe1d6`), or what `artifact_version_regex` captures from the artifact names; `branch` picks a non-default branch; only `push`, `schedule`, and `workflow_dispatch` runs count. GitHub deletes artifacts after 90 days, so a pinned or locked version stops installing. `minimum_release_age` counts from the run's start (`"0s"` for the newest build).
- Changing a `github:`/`gitlab:`/`forgejo:` tool's asset or unpack options makes the next plain `mise install` reinstall it (2026.12.19); a version installed by an older mise needs `mise install --force` once.

### Other Backend Options

```toml
[tools]
"aqua:domcyrus/rustnet" = { version = "latest", libc = "musl" }   # or "glibc"/"gnu"; strict, no fallback
"gem:internal-cli" = { version = "latest", source = "https://{{ env.GEM_TOKEN }}@gems.example.com/acme" }   # token in the URL can surface in logs and errors; keep it in env, never literal
"npm:@gmickel/gno" = { version = "2.3.0", allow_exotic_deps = ["xlsx"] }   # git/file/tarball deps aube blocks
"http:my-tool" = { version = "1.0.0", url = "file:///opt/archives/my-tool.tar.gz", checksum = "sha256:..." }
"http:polaris" = { version = "0.9.2", url = "https://ghcr.io/v2/acme/polaris/blobs/sha256:...", headers = { Authorization = "Bearer {{ env.GITHUB_TOKEN | b64_encode }}" } }
"npm:github:owner/repo" = "v1.2.0"   # git+https://, git://, github:, gitlab:, bitbucket:; version is the git ref
"pypi:azure-cli" = { version = "latest", with = ["pip"], dependency_prereleases = "allow" }
"pypi:ansible" = { version = "latest", expose = ["ansible-core"] }   # expose extra packages' entry points
```

- `pypi:` is the Python CLI backend (uv first, pipx fallback); `pipx:` remains a supported alias but is a distinct tool identity. `with`, `expose` (uv 0.8.5+), and `dependency_prereleases` (`disallow`/`allow`/`if-necessary`/`explicit`) need uv; `uvx = false` switches the tool to pipx.
- Since 2026.10.12 `python = "3.12"` (a CPython minor or exact patch) gives one tool its own Python, installed as a private dependency (not added to the shell's tools) and recorded as a `python` entry in the same lockfile scope: `"pypi:black" = { version = "latest", python = "3.12" }`. It works for uv and pipx and cannot be combined with `--python`/`-p` in `uvx_args`/`pipx_args`.
- Git subdirectories use pip's fragment, quoted, with the ref after `@`: `mise use 'pypi:git+https://github.com/o/repo#subdirectory=cli@main'` (the `.git` suffix is optional; GitHub shorthand works too).
- aqua `libc` overrides the `libc` setting for that tool and is recorded in the lockfile; reinstall with `mise install --force` to switch an installed version. Since 2026.11.10 `github:` and `packslip:` take the same per-tool `libc` (`"github:jdx/fnox" = { version = "latest", libc = "musl" }`); it never falls back to the other libc, cannot pick glibc on a musl platform, and on `github:` has no effect with `asset_pattern` or `url`.
- `pypi:` `indexes` and `sources` (2026.11.10) pin individual packages to a private index, like uv's `tool.uv.index`/`tool.uv.sources`, so public dependencies are never looked up there (unlike `registry_url`, which replaces the index for the whole graph). They need uv and a dependency graph (`mise lock`, which does not install uv: if uv is configured but not installed it fails, so run `mise install uv` first), and cannot be combined with `uvx = false`, `uvx_args`, or `pipx_args`. Index URLs cannot carry credentials; use uv's `UV_INDEX_<NAME>_USERNAME`/`_PASSWORD` in `install_env` or the environment:

  ```toml
  [tools."pypi:zensical"]
  version = "0.1.1"
  with = ["my-zensical-theme==1.2.3"]
  indexes = [{ name = "private", url = "https://pypi.example.com/simple/", explicit = true }]
  sources = { my-zensical-theme = { index = "private" } }
  ```

  Since 2026.11.11 an index can set `exclude-newer = false` to exempt it from `minimum_release_age` (as uv's per-index `exclude-newer`); use it for an index that serves no upload times, such as a PEP 503 HTML index like GitLab's, which otherwise cannot resolve. Only `false` is accepted.

- `http:` `filter_bins` (2026.11.10; string or list, also per platform) puts only the named executables on `PATH` (linked into `.mise-bins` from `bin_path`, `bin/`, or the install dir) — for archives that bundle helpers or a private runtime such as `node` that would shadow yours.
- aqua packages that ship a single `.jar` (2026.11.10) get a launcher that runs `java -jar`; add `java` to `[tools]` yourself (not on Windows).
- A `file://` URL is recorded in `mise.lock` as written, so it only works where that path exists.
- `http:` `headers` (templated values, e.g. bearer or `X-Api-Key`) go to each URL the tool sets (`url`, `version_list_url`, `version_date_url`, `checksum_url`), whichever host each is on; they are dropped on a cross-host redirect unless listed per header in `headers_forward = { X-Api-Key = ["cdn.example.com", "*.assets.example.com"] }`. Changing a token does not reinstall the tool. On a registry tool the `http:` backend installs (e.g. `sentinel`), `headers` alone go to the registry's URLs; since 2026.12.9, once a URL option is set too, they go only to the URLs set (and to registry URLs with the same scheme, host, and port), so a mirror token is not sent upstream — set `version_list_url`, `version_date_url`, and `checksum_url` to read those from the mirror as well, and `platforms.<os>-<arch>.url` to replace a per-platform registry `url`.
- `http:` `checksum_url` is verified at install since 2026.11.11 (not only recorded by `mise lock`) when neither `checksum` nor a lockfile entry pins the artifact: install fails on a mismatch or when the published checksum cannot be resolved.
- `npm:` git installs: `latest` is the repository's default branch; `mise.lock` does not pin it to a commit.
- `npm:` also installs from an `https://` tarball URL (2026.11.6), such as a pkg.pr.new preview: `[tools."npm:https://pkg.pr.new/owner/repo/@scope/pkg@343"] version = "latest"` (the whole URL is the tool name, `@` included). The version is a prefix of the tarball's SHA-256, so `mise outdated`/`mise up` refetch the URL and update when the digest changes. No `http://` or `checksum`; `mise.lock` records the version but no dependency graph. Under aube, the tarball's own URL dependencies (per-platform `optionalDependencies`) need `allow_exotic_deps` naming them.
- `github:` lookups go to the mise-versions host first, which reveals private repo names to a third party. `versions_host_exclude = ["my-org/*"]` (2026.11.8; `MISE_VERSIONS_HOST_EXCLUDE`, comma-separated; case-insensitive `owner/repo` globs) sends those repos straight to GitHub while other tools keep using the host — narrower than `use_versions_host = false`.
- `enable_backends = ["core", "aqua", "github"]` (2026.11.10; `MISE_ENABLE_BACKENDS`, comma-separated) is an allowlist of backends: an empty list (default) allows all; otherwise an identifier with an unlisted backend fails (`backend gem is not listed in enable_backends`) and a registry shorthand skips to its next allowed backend. Core tools use `core`; `disable_backends` still applies on top. It checks the configured backend, not tools a backend runs itself (the `node` behind `npm:`).
- `cargo:` honors `rename_exe` (2026.10.14) to rename the installed executable. Since 2026.12.3 a per-tool `registry = "corp"` installs one crate from a Cargo alternate registry (defined in `$CARGO_HOME/config.toml` or `CARGO_REGISTRIES_<NAME>_INDEX`), overriding `cargo.registry_name`; `registry = "crates-io"` takes one tool from crates.io. Versions are listed from a sparse index with the token from `CARGO_REGISTRIES_<NAME>_TOKEN` or `credentials.toml`; for a git index or a missing token, request an exact version.
- `aqua:` takes `rename_exe` too (2026.12.6): a string renames the package's only executable (`"aqua:helm/helm" = { version = "3", rename_exe = "helm3" }`), a table maps names or globs to new names (`rename_exe = { "tool-cli" = "tool" }`). Run `mise install --force` to apply a change to an installed version.
- `.msi` packages (2026.12.6) are unpacked like archives (as `msiexec /a` would, no registry entries or custom actions) by `http:`, and by `github:`/`aqua:` when selected explicitly with `asset_pattern` or `format: msi`; automatic asset selection never picks one. Set `strip_components` to drop the install-dir prefix (`Amazon/AWSCLIV2/…`); install once with `strip_components = 0` and check `mise where` to see the depth.
- `.dmg` and `.pkg` files (2026.12.17, macOS only) are unpacked like archives by `http:`, `s3:`, `github:`, `gitlab:`, `forgejo:`, and `aqua:`: nothing goes to `/Applications` and no installer script runs. A `.pkg`'s files land under `Payload` (`<name>.pkg/Payload` in a combined one), so set `bin_path`; `strip_components` does not apply. Asset selection never picks one, so name it with `asset_pattern`; `format = "raw"` keeps the file as downloaded.
- `aqua:` `platforms.<os>-<arch>.url` (2026.12.8) covers a platform the package has no build for: mise downloads the URL there as the `http:` backend would, with that platform's other http options (`bin_path`, `filter_bins`, …). The tool stays `aqua:`, so one `mise.lock` entry covers every platform; the URL is ignored where the package has a build, and aqua's checksum and provenance checks (and `symlink_bins`) do not apply where it is used. Use only `{{ version }}` in the URL — other template functions are evaluated on the machine reading the config and can lock the wrong download:

  ```toml
  [tools."aqua:aws/aws-cli"]
  version = "latest"

  [tools."aqua:aws/aws-cli".platforms.windows-x64]
  url = "https://awscli.amazonaws.com/AWSCLIV2-{{ version }}.msi"
  bin_path = "Amazon/AWSCLIV2"
  ```

  The `aws-cli` registry shorthand already sets these for Windows.
- `aqua:` on a host whose glibc is older than the gnu build needs (2026.12.8): after unpacking, mise installs the asset the registry recipe names instead. Install time only: `mise lock` still records the glibc build, and an asset already pinned in `mise.lock` is kept with a warning.
- `pypi:` with pipx: pipx refuses directories that group or others can write to (Ubuntu's default umask `002` creates them), parents included. Since 2026.12.8 mise fixes the tool's own install directory and, on failure, lists the offending shared parents; fix those yourself (`chmod g-w,o-w <mise data dir> <mise data dir>/installs`).
- Credentials for private hosts come from netrc; since 2026.12.3 a `machine` entry may name a port, and `conda:` repodata/channel requests use netrc too. To take a login from a command or a Git credential helper instead of a file, use `http.credentials` (2026.12.14, global config only; tried before netrc, sent only to that host, after `url_replacements`):

  ```toml
  [settings.http.credentials."artifacts.example.com"]
  command = "my-token-helper"   # prints a token, sent as Bearer; scheme = "basic" for `user:password` (or set `username`)

  [settings.http.credentials."nexus.example.com"]
  git_credentials = true        # `git credential fill`, sent as Basic
  ```

  A Basic entry for a `pypi:` index host is also passed to uv for installs and `mise lock`; uv cannot take a Bearer one.
- `gitlab:`/`forgejo:` downloads are saved under the file name in the asset's URL, not the release link's display name (2026.12.11). An archive whose URL name has no archive extension needs `format`; a raw binary takes that name minus platform suffixes, so set `bin` or `rename_exe` for another command name.
- `http:` tools can report release dates for `minimum_release_age` (2026.10.15): `version_date_expr` (expr-lang over `body`/`versions`, returning `[version, date]` pairs or a map), with optional `version_date_url` and paging via `version_date_next_expr`. Undated versions are never held back. Credentials in a URL's userinfo are stripped from `mise.lock`, and a credential query parameter (`?token=`, `?sig=`, …) makes locking fail — use `headers` or netrc.
- `pypi:` private indexes behind a keyring (2026.10.16): set `[settings.pypi] keyring_provider = "subprocess"` and a `registry_url` with a username but no password; mise runs `keyring get` for version listing and `mise lock`, as uv does, and turns it on for uv installs too (2026.12.17).
- `pypi:` `registry_url` is where a tool is listed, locked, and since 2026.12.17 also installed from. A version-only install uses it only when `uvx_args` (`pipx_args` with pipx) is empty; with installer arguments, name the registry there too (`--index`).
- `pypi:` `registry_index` (2026.10.24) controls how dependency locking, and since 2026.12.17 uv installs, use a tool's `registry_url`: `"default"` makes the registry replace PyPI (full mirrors, air-gapped), `"priority"` searches it first and PyPI second — for a registry hosting only its own packages (Gitea, Forgejo, pypiserver). A package the registry hosts is never taken from PyPI. Not recorded in the lockfile.
- `dotnet` (core) accepts `lts` and `sts` version aliases (2026.10.15).

`mise ls-remote <tool>` for a registry tool whose backends cover different version ranges (e.g. aqua before a release, packslip after) lists every range from the backend that serves it since 2026.10.13; a prefix lists only the matching range(s).

Find and filter: `mise search npm:<name>` also queries that package registry (`npm:`, `cargo:`, `gem:`, `dotnet:`, and `conda:` since 2026.12.17), `mise search --all` searches every backend, and tools named in `[tool_alias]` are listed too; `mise ls --backend go --backend cargo` filters and `mise ls --grouped` groups by backend.

## npm Backend Safety

The `npm:` backend installs one global package at a time. The default `npm.package_manager = "auto"` uses mise's **embedded** `aube` — in-process, no node or package-manager CLI required. Setting it to `aube_cli`, `bun`, `pnpm`, or `npm` shells out to that tool, which must then be installed. `npm.shell_out = true` forces the npm CLI for metadata and installs.

Lifecycle scripts are install-time code execution. The backend-neutral approval option is `allow_builds`:

```toml
[tools]
"npm:some-tool" = { version = "latest", allow_builds = ["esbuild", "sharp"] }
```

How it is applied per package manager:

- `aube` (default) and `aube_cli`: written to the install's `aube.allowBuilds`. `allow_builds = true` allows every dependency build script.
- `pnpm`: one `--allow-build=<pkg>` flag per package (pnpm v10.4.0+). `allow_builds = true` passes `--dangerously-allow-all-builds`.
- `npm` 11.16.0+: passed as `--allow-scripts=<pkg>`; `allow_builds = true` passes `--dangerously-allow-all-scripts`. Older npm keeps `--ignore-scripts=true`.
- `bun` (since 2026.12.11; before, `allow_builds` had no effect): written to the install's `trustedDependencies`. Without `allow_builds` mise writes an empty list, so Bun's default trusted packages (`argon2`, `node-pty`, …) no longer run their scripts either; name them. `allow_builds = true` runs `bun pm trust --all` after the install.

`aube_args` is **ignored** under the default embedded installer and only forwarded in `aube_cli` mode. `pnpm_args`, `bun_args`, and `npm_args` are raw extra args for their own package manager. Use `npm_args = "--ignore-scripts=false"` only when every package in the install graph may run lifecycle scripts.

Other aube-only options:

- `trust_policy_excludes = ["undici@^5"]` — reviewed exceptions to aube's `trustPolicy=no-downgrade`.
- `allow_low_downloads = true` — admit a package below aube's weekly-download threshold. A tool resolved from `mise.lock` is already exempt.
- `node = "26"` (2026.11.15) — pins the Node a CLI's executables run on, independent of the project's `node`: mise installs that Node alongside the tool and writes the launchers with its absolute path (`PATH` is untouched, so child processes still see the project's `node`). Each `node` value gets its own install copy; `mise prune` keeps the bound Node while used. It is an error with any other `npm.package_manager`, and locked mode (`--locked`, `locked = true`) refuses it because the Node is not yet in `mise.lock`. Example: `"npm:@earendil-works/pi-coding-agent" = { version = "0.86.1", node = "26" }`.

For private `npm:` Git sources keep credentials in git's credential helper, not the URL: `mise.lock` drops URL credentials, but the install's `package.json`/`aube-lock.yaml` keep them. A project-config tarball or http(s) Git URL on a host other than github.com, gitlab.com, or bitbucket.org needs trust (see [advanced.md](advanced.md)). Since 2026.11.15 tarball-URL versions are the tarball's whole SHA-256, not a prefix.

`minimum_release_age` is forwarded into transitive dependency resolution by the `npm:` and `pipx:` backends; the embedded aube installer honors it natively. Since 2026.12.10 an exact `npm:` version request is still not filtered itself, but its dependencies get the cutoff.

**Provenance (breaking in 2026.11.1):** `npm.provenance` is now **on by default** (`MISE_NPM_PROVENANCE`). With the embedded aube installer, mise verifies the Sigstore provenance the tool's own package publishes (not its dependencies) against the integrity it locks, accepting GitHub Actions and gitlab.com CI provenance, and records the source repository in `mise.lock` (since 2026.12.10 `mise lock` records it too, so the first install leaves the lockfile unchanged); later installs must show the same repository. A package with no provenance (or a private registry serving none) installs as before — unless `mise.lock` already pins a repository for it. A package whose provenance does not verify, or whose repository changed, now fails to install. Other `npm.package_manager` values and checksum-pinned local archives install unchecked. Verification fetches Sigstore trust roots, so a network that blocks them breaks installs of packages that publish provenance until you set:

```toml
[settings.npm]
provenance = false   # still verified while the paranoid `provenance` category is on
```

Attestations are fetched from `registry.npmjs.org`, so a package `.npmrc` routes elsewhere installs unchecked unless `mise.lock` pins its repository (then mise asks that registry, with `.npmrc`'s credentials, and fails if it serves none). To verify through an authenticated mirror that also serves attestations (Artifactory/Nexus npm remote), list it in `npm.provenance_mirrors = ["https://artifactory.example.com/artifactory/api/npm/npm-remote/"]` (2026.12.3).

## Tool Stubs

Tool stubs are executable files with embedded TOML interpreted by `mise tool-stub`. They are useful for lazy-loading project-local tools and HTTP-distributed binaries.

```bash
mise generate tool-stub ./bin/rg \
  --platform-url linux-x64:https://example.com/rg-linux.tar.gz \
  --platform-url https://example.com/rg-aarch64-apple-darwin.tar.gz
mise generate tool-stub ./bin/rg --lock
```

Generated HTTP stubs can include platform URLs, checksums, binary paths, and a `[lock]` section. Use:

- `--fetch` to fill missing checksums/sizes for an existing stub.
- `--lock` to pin exact version and platform URLs/checksums.
- `--checksum-algorithm sha256` when a consumer needs SHA256 (default is `blake3`); it cannot be combined with `--lock` or `--skip-download`.
- `--bootstrap` when the stub should install mise before running.
- `mise tool-stub ./bin/tool -- --version` for direct troubleshooting. A relative stub path resolves from the starting directory (`MISE_CD` does not change it; `-C`/`--cd` does).

Since 2026.11.16 `mise generate tool-stub --lock` needs the project's trust before reading a stub, and in safe mode refuses a stub that sets tool options.

A `.cmd` launcher is written beside the stub whenever the stub could run on Windows, on every host platform, so a committed stub works for a Windows clone. Executing a stub tracks it in `~/.local/state/mise/tracked-stubs`, and `mise prune` keeps the tool versions a tracked stub needs.

For a machine-wide catalogue of ordinary tools the docs now steer to `lazy = true` in `[tools]` rather than standalone stubs; stubs remain right when the executable file itself must carry a portable tool definition.

## Lazy Tools And Wrappers

`lazy = true` installs a tool the first time one of its commands runs instead of during `mise install`:

```toml
[tools]
node = { version = "24", lazy = true }
"github:example/acme" = { version = "1.2.3", lazy = true, lazy_bins = ["acme", "acmectl"] }
```

Registry shorthands get bootstrap shims from registry `bins` metadata; explicit backends must list `lazy_bins`. A bare `mise install` skips lazy tools — use `mise install --include-lazy` or name the tool. Run `mise reshim` after editing a lazy declaration by hand.

`[wrappers]` routes a command through another program while keeping its name:

```toml
[wrappers]
terraform = "tofu"

[wrappers.python]
command = "uv"
args = ["run", "python"]
```

Since 2026.12.8 a wrapper may name its own command, to add `env` or `args` only when that command runs (it needs one of the two). The command keeps its name and shell completion, the variables are not exported into the shell, and the programs it starts inherit them:

```toml
[wrappers.rclone]
command = "rclone"
env = { RCLONE_CONFIG = "{{ config_root }}/rclone.conf" }
```

Run `mise reshim` after adding or removing a wrapper. Since 2026.10.13 `command`, `args`, and `env` values are templates (`command` sees only `vars`, `config_root`, `config_source`, and the process env); wrap a literal `{{` such as Docker's `{{.Names}}` in `{% raw %}…{% endraw %}`.

Since 2026.11.8 `args` and `env` templates see `argv`, the arguments the user typed after the command (not the wrapper's own `command`/`args`; they are still forwarded unchanged, and `argv[0]` on an empty list just compares unequal):

```toml
[wrappers.rails]
command = "fnox"
args = ["--profile={{ 'test' if argv[0] == 'test' else 'development' }}", "exec", "--", "rails"]
```

The `cargo`, `npm`, and `pipx` backends install without command wrappers on PATH, so a `cargo` wrapper does not intercept `cargo install` for a `cargo:` tool. Since 2026.11.15 the wrapper directory is the first `PATH` entry under `mise exec`, tasks, and `mise env` (ahead of e.g. `~/.cargo/bin`), so scripts started there get the wrapper too; a wrapper shim left by another project does nothing in a project that does not wrap that command.

Since 2026.12.4, in a shell with `mise activate` (not Windows, not `--shims`), a wrapper remembers the command its first call ran and replays it without loading config, until a config/lock/`[[watch_files]]` file, installed tools, a `MISE_*` variable, `PATH`, or the directory changes. Templated wrappers, unstable `[env]` values, missing non-lazy tools, `auto_update`, and sandboxing disable the replay. `shims.wrapper_cache = false` turns it off; `mise cache clear` forgets it.

A shim never trusts config: in an untrusted project it prompts or fails, even for a globally declared tool — which breaks editors and coding agents starting MCP servers in fresh clones or worktrees. Since 2026.12.2 global `[settings.shims] untrusted_config = "skip"` makes the shim warn and run without the untrusted file (its tool versions and `[env]` do not apply, so the version may differ from the project's).

## Upgrade And Prune

```bash
mise upgrade                 # replaced versions are pruned after upgrade.prune_after (24h)
mise upgrade --no-prune      # keep the old install; same as upgrade.auto_prune = false
mise upgrade --prune         # uninstall the replaced version immediately
mise ls --prunable
mise prune --dry-run         # prints the exact paths that would be removed
mise install --include-task-tools
```

`mise upgrade --global [tool]` (2026.10.7; `-g` since 2026.12.14, also on `outdated` and `run`) upgrades only the global config's requests, even inside a project that pins its own version, and never touches project config or lockfiles; `mise outdated --global [tool] --json` reports what it would install (`{}` = up to date). Self-updating tools (coding agents, editors) should update through these two commands instead of their own updater, which would overwrite `installs/<tool>/<version>/` or install an unmanaged copy.

`mise upgrade --bump` keeps the config's precision (`"20"` → `"22"`). Since 2026.10.18 `--bump --pin` (or the `pin` setting, `MISE_PIN=1`) writes the resolved version instead, replacing `latest` or `"20"` with e.g. `"24.14.0"`.

A per-tool `bump = false` (2026.11.12; not in `.tool-versions`) keeps a tool out of `mise upgrade --bump` and `mise outdated --bump`: it upgrades within its request and `mise.toml` is not rewritten. Naming it (`mise upgrade node --bump`) still bumps it: `node = { version = "22", bump = false }`. Since 2026.12.8 it is also left out of `mise upgrade`'s note about newer versions outside the configured ranges.

`mise audit [tool@version…] [--json]` (2026.11.12) looks up the configured tool versions in OSV.dev and lists advisories (exit 1 when any are found). It covers npm, pipx, cargo, gem, go, and dotnet packages, github/aqua/packslip tools by repository and tag, and the core go, node, python, deno, bun, and erlang; other tools are reported as not checked. Severity falls back to the advisory's CVSS v4/v3/v2 vector (2026.12.0; `--json` includes `cvss` and each entry's `source` file). `--monorepo` (2026.12.3; needs `monorepo_root = true` and explicit `config_roots`) checks the root and every config root in one run; `--no-global` drops tools only global/system config or `MISE_<TOOL>_VERSION` asks for. `--format sarif` (2026.12.2; also `table`, `json`) writes a SARIF 2.1.0 log for GitHub code scanning, pointing each result at the config line (or included file) that requests the tool: `mise audit --monorepo --no-global --format sarif > mise-audit.sarif`. `mise upgrade --vulnerable` upgrades only the affected tools, within their range (or to the newest with `--bump`), and warns when no fixed version exists. `--inactive` (2026.12.19) checks every installed version, not only configured ones; `mise upgrade --vulnerable --inactive` acts on them.

`mise sbom [--no-global] [--monorepo]` (2026.12.9) prints a CycloneDX 1.6 JSON bill of materials of the same tools `mise audit` reads, one component per tool version, with a package URL where `mise audit` can look the tool up. Download URLs, checksums, and provenance come from `mise.lock` for every locked platform, so run `mise lock` first (an unlocked tool is listed with no artifacts and `mise:locked` = `false`): `mise lock && mise sbom --no-global > mise.cdx.json`. It does not list what is inside a tool (npm or Python dependencies) or licenses, and exits 1, still printing the document, when a version does not resolve.

`mise upgrade --pr` (2026.12.9, experimental) upgrades the project (never global tools), pushes branches to `origin`, and opens or rewrites GitHub pull requests listing old and new versions, release notes, and advisories fixed — a way to stay current without Renovate or Dependabot. The checkout is left as it was; it needs a clean working tree and a GitHub token. Because it pushes and opens pull requests, run it only when the user asked for that; `mise upgrade --pr --dry-run [--json]` previews them. What it covers depends on the flags and config:

- **On its own**, with no `[upgrade_prs.groups]`, it uses built-in groups since 2026.12.18 (before, a single in-range tools pull request): one pull request each for tools and `[skills]`, for every package manager with a lockfile (Cargo, npm, Go, Bundler, uv) or `[deps.<name>.upgrade]` provider, for GitHub Actions, and for Docker images. Tools and Cargo/npm requirements move **past** their configured ranges, and each breaking package update gets a pull request of its own. Releases must be 7 days old (or `minimum_release_age` if set), except for Go, custom `run` providers, and Cargo before 1.97.
- **With tool names or a flag that says what to upgrade** (`--bump`, `--deps`, `--vulnerable`, `--exclude`, `--pr-branch`, `--pr-verify <task>`, …) it opens a single pull request on `mise/upgrade`, against the current branch (`--pr-base`; `--pr-title`). Without `--bump`, tools stay in range and only `mise.lock` moves. `--deps` adds the project's lockfiles (see `mise deps upgrade` in [advanced.md](advanced.md)); `--bump` applies only to tools and `[skills]`. `--pr-verify` runs the task first and opens nothing if it fails or changes config or lockfiles.
- **With `[upgrade_prs.groups]`** it follows them (below).

`mise generate github-action --upgrade-pr --write` writes a weekly `.github/workflows/mise-upgrade.yml` that runs a bare `mise upgrade --pr` through `jdx/mise-action/upgrade@v5` (not on GitHub Enterprise Server); `--task test` makes it a single pull request (`--bump --pr --pr-verify test`, plus `--deps`). The repository must allow GitHub Actions to create pull requests. The workflow's own `GITHUB_TOKEN` starts no CI on them and cannot update workflow files, so for those store a fine-grained token (contents, pull requests, and workflows: write) as a secret and pass `--token-secret UPGRADE_TOKEN`.

Working with the pull requests:

- A run with nothing to update closes its stale pull request, and one a person closed is not reopened until something in it has a newer version. A branch whose tip is not mise's own commit is left alone until someone deletes it or ticks the rebase box in the **comment** mise adds, which **replaces** those commits (the workflow then runs `mise upgrade --pr --pr-rebase <number>`). Regenerate older workflows, which looked for the box in the description.
- For Cargo and npm, a release that fixes a known vulnerability in a locked version skips the release age (2026.12.18): mise sends the names and versions of the locked public packages to OSV.dev. `mise deps upgrade` does the same.
- `[upgrade_prs]` in a project's `mise.toml` replaces the built-in groups with one pull request per group, on `mise/upgrade-<group>`:

```toml
[upgrade_prs]
minimum_release_age = "7d"          # a group may override it; a tool's own option still wins
automerge = true                    # 2026.12.16: for every group (2026.12.15: per group); GitHub auto-merge
commit_message = "build(deps): {{ summary }}"   # 2026.12.16: commit and PR title; also `group`, `breaking`; default "chore(deps): …"

[upgrade_prs.groups.tools]
tools = ["*"]                       # within each requested version

[upgrade_prs.groups.node-major]
tools = ["node"]
bump = true                         # raise the requirement itself
automerge = false                   # wait for review

[upgrade_prs.groups.cargo]
cargo = ["*"]                       # a provider key: cargo, npm, go, bundler, uv, docker, github-actions, or a custom one
bump = true
breaking = "separate"               # each breaking update gets its own pull request
```

- First matching group wins (a tool can be in one group with `bump`/`pin` and one without). Other group keys: `exclude_tools`, `pin`, `dir`, `age_exclude`, `exclude_paths`, `verify` (a task that must pass), and since 2026.12.14 `exclude_packages` and `source_urls` (cargo crates by repository). Go, and custom providers that use `run`, cannot apply a release age: give their group `minimum_release_age = "0s"`. Cargo needs 1.97+ for one.
- With groups, `mise upgrade --pr` refuses `--bump`, `--deps`, and tool names. Preview with `mise upgrade --pr --dry-run [--json]`, run some with `--group 'cargo*'`, and regenerate the workflow (`--daily-group <glob>` runs some groups every day; use `verify` instead of `--task`).
- `automerge` merges at once when branch protection requires no checks, so make the CI checks required before turning it on. It never applies to an update split off by `breaking = "separate"`.
- CI jobs that push follow-up commits can mark them as fixups so mise keeps updating the branch (2026.12.15): end the message with `Mise-Upgrade-Fixup: <branch>`, or list the author's email in `[upgrade_prs] fixup_authors`.

Since 2026.12.9 a registry tool marked deprecated shows its notice in `mise doctor` and `mise outdated` for a tool the config requests (not only at install), and as `Deprecated:` in `mise tool <tool>`.

`mise prune` leaves the system installs directory (`mise install --system`) alone; `mise prune --system [--dry-run]` (2026.11.12) prunes it instead, using `sudo` when needed. It only knows the configs your user loads, so preview first: another user may still need a version. A system install replaced by `mise upgrade` is pruned after `upgrade.prune_after` unless that needs `sudo`; then it is kept until `mise upgrade --prune` or `mise prune --system`.

Since 2026.12.19 `mise prune` deletes nothing when it cannot see every running process (e.g. inside a sandbox), since one might be using a version.

Since 2026.12.20 mise remembers which versions each tracked config needed and keeps them while it cannot fully read that config: invalid, untrusted, inaccessible, with an unknown top-level field (`[tool]` for `[tools]`), or with a task file that fails to load. `mise prune` names the reason (`… is kept: needed before by ~/src/app/mise.toml (not trusted)`), and `mise unuse` and `mise upgrade --prune` keep such versions too. Fix or trust the config to release them; otherwise they go once it is deleted (a project on an unmounted drive counts as deleted) or unused for `prune.forget_unused_after` (default 90 days). Problems in other projects' configs no longer show as warnings on `mise install`, `use`, or `reshim`; run `mise prune --dry-run` to see them.

`mise unuse <tool>` without a version prunes all of that tool's unused versions; a version still needed by a tracked config or tool stub is kept and mise names the file.

`-l` on `mise upgrade` (and `mise outdated`) is a deprecated shorthand for `--bump`; use `-b`/`--bump`.

Scope flags (2026.10.22): on `ls`, `outdated`, `upgrade`, and `tasks ls`, `--no-global` selects only non-global config (parent directories included; also skips system config and `MISE_<TOOL>_VERSION`). `--local` there means the same but is deprecated: silent for now, warns from 2027.1.0, removed in 2027.7.0. `--project` (on `ls` and `uninstall`) means the nearest project's config files only: `mise ls --project` previews what `mise uninstall --project` removes (it asks first). `settings --local` and `lock --local` are unchanged. Older mise rejects `--no-global`, so keep `--local` in scripts shared with older clients for now.

`prune.exclude = ["node", "aqua:BurntSushi/ripgrep"]` (`MISE_PRUNE_EXCLUDE`) keeps every version of those tools from `mise prune`, `ls --prunable`, and post-upgrade pruning — for tools something outside mise reaches by install path (a virtualenv, an editor SDK). `mise uninstall` is unaffected.

Global tools can keep themselves current with the per-tool `auto_update` option, in **global config only**:

```toml
# ~/.config/mise/config.toml
[tools]
claude = { version = "latest", auto_update = true }   # every tool_update.check_duration (24h)
node = { version = "22", auto_update = "6h" }         # stays within 22.x; minimum 1h
```

When a shim or `mise x` is about to run the tool and the interval has passed, mise upgrades it first (warning and running the installed version on failure). Since 2026.10.7, in a shell with `mise activate`, a prompt whose checks are due starts the updates of every opted-in tool in the background without waiting; the new version is used after the next prompt refresh, and failures show in `mise doctor`. Exact pins, offline, CI, and `locked = true` never update; tasks never update. Only installed tools are updated (an un-run lazy tool is left alone), and a global lockfile entry moves with the update. A project that sets its own version of the tool is not updated.

To opt in every global tool at once, set `tool_update.global_auto = true` (or an interval such as `"12h"`; `MISE_TOOL_UPDATE_GLOBAL_AUTO`) in global `[settings]`; a tool's own `auto_update`, including `auto_update = false`, still wins. Updates respect `minimum_release_age` (default `24h`), so a release can take 24–48h to land. For background updates instead, declare `[bootstrap.services.mise-tool-update] builtin = "tool-update"` and run `mise bootstrap services apply`. Failures show in `mise doctor`. `mise use -g --tool-option auto_update=true node@22` writes the option. To update mise itself before each automatic update pass, set `tool_update.self_update_first = true` (2026.11.11; global only, needs `self_update.auto = true`); if the mise update fails, the tools are skipped until the next interval and `mise doctor` shows the error.

For IDEs and programs that cannot run mise, each tool's install directory has runtime symlinks (`latest`, `3`, …) and, since 2026.10.8, a `global` link to the version global/system config selects (e.g. point a JDK or Maven home at `~/.local/share/mise/installs/maven/global`); it follows `mise use -g` and ignores project config.

### Install Layout

Experimental and opt-in: `install_layout = "identity"` (plus `experimental = true`) names each installation `installs/<label>-<hash>/` by backend, version, platform, and install-affecting options, with `installs/<tool>/<version>` kept as a link. Shorthand and full backend spellings then share one install, and variants of one version can coexist. Existing installs stay put; `mise installs migrate [--dry-run] [tool@version]` reinstalls them into the new layout. `mise installs ls [tool] [--json]` lists installations (`selected`, `pinned`, `shared`) and `mise installs select <installation>` picks the one requests without a lockfile use. `http:`, `rust`, and `dotnet` keep the legacy layout. Since 2026.10.10, on Windows `experimental = true` alone turns the identity layout on; set `install_layout = "legacy"` there to keep the old one.

## Agent Skills

Besides skills that `packslip:` tools ship, `[skills]` (2026.12.3, **experimental**: needs `experimental = true`) declares agent skills (a directory holding `SKILL.md`) from a GitHub repository, a GitHub Enterprise host (2026.12.7), any other git repository (2026.12.8), or a local path. The key is the name it is linked under; project config links into the project, global config under `~`. A declared skill wins over a tool's skill of the same name.

```toml
[settings]
experimental = true

[skills.web-design-guidelines]
source = "github:vercel-labs/agent-skills"
path = "skills/web-design-guidelines"   # default skills/<name>; "." = SKILL.md at the repo root (2026.12.6)
ref = "main"                            # branch, tag, or commit; default branch when omitted
patches = ["patches/web-design-guidelines.patch"]   # 2026.12.6; unified diffs relative to the skill dir
exclude = ["scripts/**"]                # 2026.12.9: globs of files left out of the linked skill
frontmatter_remove = ["license"]        # 2026.12.9: drop keys from SKILL.md's frontmatter
frontmatter = { disable-model-invocation = true, metadata = { owner = "me" } }   # 2026.12.9: set keys; a table merges into upstream's

[skills.hk-configure]
source = "github:jdx/hk"
version = "2"          # 2026.12.4: follow GitHub releases (latest / prefix); not with `ref`

[skills.release-notes]
source = "path:skills/release-notes"   # 2026.12.4: linked in place, never fetched or locked

[skills.triage]
source = "github:example/team-skills"
dirs = [".claude/skills"]              # 2026.12.8: link only into these of skills.dirs / skills.global_dirs

[skills.anthropics]                    # 2026.12.8: one entry for every skill of a directory; the key is only a label
source = "github:anthropics/skills"
path = "skills/*"                      # each direct child holding SKILL.md; "*" = the repo root
ref = "main"

[skills.review]
source = "git::ssh://git@git.example.com/my-org/my-repo.git"   # 2026.12.8: any repo git can clone
path = "skills/review"
ref = "v1.2.0"                         # no `version` for git:: (it follows GitHub releases)

[skills.toolkit]
source = "node_modules:@acme/toolkit"  # 2026.12.17: from an npm package the project has installed
path = "skills/*"                      # default skills/<name>, as for a repository
```

```bash
mise skills add https://github.com/anthropics/skills/tree/main/skills/pdf   # 2026.12.4: writes [skills] from a URL
mise skills add github:jdx/hk skills/hk-configure skills/hk-debug           # several dirs; -g, --ref, --name, --dry-run
mise skills add --all github:anthropics/skills [dir]                        # 2026.12.8: one entry per skill in `skills` (or dir); declared ones are kept, so re-run to add new ones. 2026.12.9: with no dir and no skill in `skills`, the whole repository is searched (not `.`-named dirs); preview with --dry-run
mise skills add "git::ssh://git@git.example.com/my-org/my-repo.git//skills/review?ref=v1.2.0"   # 2026.12.8
mise install          # fetches declared skills; an unfetchable one fails the command after the rest install
mise skills ls
mise skills sync      # link into skills.dirs (or skills.dir); --global for ~, --prune to drop stale links
mise skills sync --agents-md   # 2026.12.11: also add a line to the project's AGENTS.md telling agents to run `mise status`
mise skills upgrade [name] [--dry-run]   # re-resolve ref/version; a full commit SHA never moves
mise skills upgrade --bump [name]        # 2026.12.12: move `version` to the newest release line ("2.12" -> "2.17"); `mise upgrade --bump` does too
mise skills remove pdf   # 2026.12.11 (alias rm; -g, --path, --env); links go with the next `mise skills sync --prune`
mise outdated         # lists skills as skill:<name>; plain `mise upgrade` moves them too
```

`[settings.skills] dirs = [".agents/skills", ".claude/skills", ".github/skills"]` and `global_dirs = [...]` (2026.12.4) link into several agent directories; mise tracks its links in `.mise-skills.json` and never visits a directory removed from the list (clean it with `mise skills sync --dir <dir> --prune`). A link stays recorded while it points where mise pointed it, and sync leaves any other link or file alone; if sync reports an unrecorded link into mise's installs, remove the link and sync again.

To keep global skills out of Claude Code, set `skills.global_dirs = [".agents/skills"]` **before** the first global sync: with no directory settings that sync links `~/.claude/skills` to `~/.agents/skills` (2026.12.20: also when the latter already existed; an existing file, directory, or link at `~/.claude/skills` is left alone), and changing the setting later does not remove the link. Through that link, whatever a project writes to `~/.claude/skills` is shared with the other agents, and `mise skills sync --global --prune` can remove it.

Since 2026.12.8:

- **Per-skill `dirs`**: each entry must be one of the directories sync already links into (otherwise mise warns and skips it). After adding `dirs` to a linked skill, `mise skills sync --prune` removes mise's links elsewhere; `mise skills sync --dir <dir>` ignores `dirs`. Skills that tools ship have no `dirs` and go everywhere.
- **Directory entries** (`path = "skills/*"`): the whole entry stands at one commit, so a skill the repository gains arrives only when the entry moves — `mise skills upgrade [--dry-run]` lists what it adds and removes, and naming one of its skills moves the whole entry. A skill declared on its own wins over a same-named one from a directory (the way to pin or patch one); a directory entry takes no `patches`, and two directory entries of one file cannot hold the same name. In a monorepo, projects taking the same directory at the same `ref`/`version` share one lock entry, and upgrading it needs `[monorepo].config_roots`.
- **`git::<url>`** (`ssh://`, `git@host:path`, `https://`, `http://`, `file://`): git fetches with the SSH agent or credential helpers; mise never prompts and the URL cannot hold a password. `patches`, `mise.lock`, and `mise skills upgrade` work as for GitHub; Git LFS files arrive as pointer files.
- **`skills = false` tool option**: `"packslip:github.com/jdx/hk" = { version = "latest", skills = false }` keeps the tool but leaves its skills out of `mise skills sync` and `mise skills ls` (also per platform under `platforms.<os>-<arch>`). It belongs to the config entry that sets it, so a project listing the tool again without it gets the skills. Existing links stay until a sync with `--prune` (or `skills.prune`); the skills are still fetched at install (`skills.fetch = false` stops that for every tool).

Since 2026.12.9:

- **`exclude`**: globs relative to the skill's directory (`*` stays within one name, `**` crosses directories; matching a directory leaves out everything in it; matching `SKILL.md` is an error). It applies before `patches`, and on a directory entry to each of its skills. It only limits the linked files: `SKILL.md` may still tell the agent to run a script that is not there, and the full skill stays in mise's data directory, which is what `mise.lock` pins. `mise skills ls --json` lists what was left out under `excluded`. After changing it, run `mise install` and then `mise skills sync`.
- **`frontmatter` / `frontmatter_remove`**: change a fetched skill's YAML frontmatter (description, invocation policy) without a patch to maintain. Keys not named stay as upstream wrote them, the body is never changed, patches apply first, and mise does not check the keys. A directory entry takes them too (unlike `patches`) and applies them to each of its skills; a skill declared on its own uses its own entry's. Install fails when `SKILL.md` has no frontmatter or invalid YAML: patch such a skill instead. `path:` skills take neither these nor `exclude`. Since 2026.12.16 an upgrade that moves the skill warns when upstream changed a key the entry overrides, showing the old and new values: check whether the override still fits.
- **`node_modules:` skills** (2026.12.17): the package manager pins the version, so mise fetches and locks nothing and the link follows package upgrades. Install the dependencies first, then run `mise skills sync` (e.g. from a `prepare` script), and again when the package adds or removes a skill. No `ref`, `version`, `exclude`, or `patches`; `frontmatter` and `frontmatter_remove` work since 2026.12.19 on a copy that only `mise skills sync` refreshes. Yarn Plug'n'Play is not supported.
- **Built-in `mise` skill** (2026.12.10): mise carries an agent skill named `mise` for the running version, with its documentation as Markdown under `docs/`. `mise skills ls` lists it, and `mise skills sync --global` or `mise skills sync --dir <dir>` link it; a plain project `mise skills sync` does not. A skill named `mise` that `[skills]` declares or an active tool ships is used instead, and `skills.builtin = false` (`MISE_SKILLS_BUILTIN`) leaves it out. Every docs page is also served as Markdown at its address with `.md` in place of `.html`, indexed by `https://mise.jdx.dev/llms.txt`.
- **Claude Code plugin** (2026.12.18): `/plugin marketplace add https://mise.jdx.dev/claude-code/marketplace.json`, then `/plugin install mise@mise`, adds a hook that loads the project's mise environment into Claude's shell and a short skill pointing at the built-in one. It does not install mise or tools and does not trust config; start a new session afterwards, and remove a hand-written `mise hook-env` hook.
- **Plugins for other agents** (2026.12.20), all with a short skill that points at the built-in one; none trusts config or installs mise. Per-agent steps are in the Agent Shell Setup doc in [sources.md](sources.md).
  - Codex (`codex plugin marketplace add jdx/mise --sparse .agents/plugins --sparse packaging/agents/mise`, then `codex plugin add mise@mise`), GitHub Copilot CLI (`copilot plugin marketplace add jdx/mise`, then `copilot plugin install mise@mise`), and Cursor get only the skill, which tells the agent to use `mise exec` or `mise run`.
  - OpenCode and Pi, installed from a checkout of `packaging/agents/mise`, also load the project's tools and `[env]` (secrets included) into each shell command, from the directory it starts in. That needs mise 2026.12.20 and config trusted beforehand, even in CI; if the lookup fails, the command silently keeps its original environment.

`mise install --monorepo` links each project's skills in that project when `skills.auto_sync` is on (2026.12.18).

GitHub Enterprise (2026.12.7): list the host in **global** config, `[settings.github] enterprise_hosts = ["github.mycompany.com"]` (ignored in project config, so a project cannot choose where the token goes; every user of the config must list it), then use `source = "github:github.mycompany.com/my-org/my-repo"` or give `mise skills add` the host's URL. mise refuses unlisted hosts before sending anything; `ref`, `version`, `patches`, and `mise.lock` work as for github.com.

`mise.lock` pins each declared skill as `[[skills.<name>]]` with `commit` and a `checksum` of the fetched files; `mise lock`, `--check`, and `--bump` cover skills, `locked` mode errors on an unlocked one, and an install whose files do not match fails. Recording a skill moves the lockfile to `lockfile_version = 6`, which older mise cannot read — update everyone first. Without a lockfile, mise keeps the commit first resolved until the skill is upgraded. `minimum_release_age` holds back new releases and branch commits (`--minimum-release-age 0s` overrides). Fetched copies are shared and read-only; an edited copy is moved aside and refetched, so change a skill with `patches` (a patch that stops applying fails `mise skills upgrade`/`mise lock --bump`, leaving the skill where it was) or vendor it as a plain directory. mise runs nothing from a skill, but agents act on it: review what is declared. Safe mode ignores a project's `[skills]`, except that since 2026.12.10 `mise lock` (`--bump` included) still pins those from GitHub in `mise.lock` without linking them, so a bot such as Renovate can keep skills current (it needs `MISE_EXPERIMENTAL=1` in its environment, because safe mode does not apply a project's `[settings]`; `git::` sources and skills with a patch outside the project are left as they are). Paranoid `config` requires `ref` to be a full commit SHA.

## Version Files

mise reads `.tool-versions` and can use asdf plugins when needed. When migrating, prefer a `mise.toml` with `[tools]` because it also supports env vars, settings, tasks, options, and lockfiles.

`MISE_USE_TOML=0` (which makes `~/.tool-versions` a global config and the `mise use -g` target) is deprecated: mise warns once per run and the variable will be removed in 2027.11.0. Use `mise use --path .tool-versions` to write one (in a directory whose only config is `.tool-versions`, plain `mise use` writes there), and `MISE_GLOBAL_CONFIG_FILE=~/.tool-versions` to keep it as the global config.

Idiomatic version files (`.python-version`, `.nvmrc`, `package.json`, …) are disabled by default:

```bash
mise settings add idiomatic_version_file_enable_tools node
mise settings add idiomatic_version_file_disable_files node:package.json
```

Since 2026.12.16 `idiomatic_version_file_enable_tools` lists from several config files are combined, so a project can add a tool to the global list; `[]` drops the lower-precedence lists, and the env var replaces them all.

mise reads fields that state the version a project is *built with*, not compatibility floors. `package.json` `devEngines` and `packageManager` are read; `engines` is not. In `go.mod` (and `go.work`, which wins when a workspace is active), only `toolchain goX.Y.Z` is read — or an exact three-part `go X.Y.Z` line when there is no `toolchain` line. Since 2026.11.0 a bare `go X.Y` floor no longer selects a Go version, `CMakeLists.txt` (`cmake_minimum_required`) is no longer a version file, and the `idiomatic_version_file_ignore_minimum_versions` setting is gone; add a `toolchain` line, `.go-version`, or a `mise.toml` entry instead.

## Ruby

mise installs a precompiled Ruby binary when one exists and otherwise falls back to compiling with `ruby-build`. Set `ruby.compile=false` on hosts without a build toolchain so installs fail loudly instead of falling back; `ruby.compile=true` forces source builds.

## Java

**Breaking in 2026.10.5:** versions without a vendor prefix (`java@21`, `lts`, `latest`) now install Eclipse Temurin builds — `java.shorthand_vendor` defaults to `temurin` instead of `openjdk`, whose jdk.java.net builds stop at the next feature release (`java@21` was stuck on 21.0.2). Installed OpenJDK versions keep working, but `mise install --locked` fails on old shorthand lock entries. Keep OpenJDK with `java.shorthand_vendor = "openjdk"` or `java = "openjdk-21"`; move to Temurin with `mise lock --bump java` and commit. Temurin has no Java 9, 10, or 12–15 builds (use `openjdk-12` etc.), and shorthand versions now carry its build suffix (`21.0.12+101.0.LTS`).

## Auto Install

`mise exec` and `mise run` can auto-install missing tools when auto-install settings are enabled. The shell "command not found" handler (`not_found_auto_install`, default on) installs configured registry tools; `not_found_auto_install_registry = true` (default off) also installs an *unconfigured* tool when exactly one registry entry provides the command, adding it to the global config. For deterministic CI, prefer:

```bash
mise install --locked
mise run test
```
