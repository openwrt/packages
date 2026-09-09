# Go toolchain package

Upstream Go releases are announced on [golang-announce](https://groups.google.com/g/golang-announce).
Source archives and checksums are published at [go.dev/dl](https://go.dev/dl).

## Relevant directories and files

- `lang/golang/golang/` - Dummy package pointing to `GO_DEFAULT_VERSION` so
  consumers can depend on the default toolchain via `PKG_BUILD_DEPENDS:=golang/host`.
- `lang/golang/golang1.<minor>/` - Versioned Go toolchain package directory.
- `lang/golang/golang-values.mk` - Defines `GO_DEFAULT_VERSION` and shared Go
  build variables.
- `lang/golang/golang-bump-packages.sh` - Helper script for bumping Go consumer
  packages in stable branches.

## Commit format

Include all addressed CVEs as `Fixes:` trailers in version update commits:

```yaml
Fixes: CVE-YYYY-NNNNN
Fixes: CVE-YYYY-MMMMM
```

Include the upstream release link in the commit body:

```yaml
Changes: https://github.com/golang/go/issues?q=milestone%3AGo1.<minor>.<patch>+label%3ACherryPickApproved
```

## Adding a new major version in main

Keep only the single latest Go toolchain version in main.

1. Copy the current version directory to the new minor release (for example,
   `golang1.27` to `golang1.28`).
2. Update the version and archive hashes in the new `Makefile`.
3. Check `go tool dist list` and update `HOST_GO_VALID_OS_ARCH` in the new
   `Makefile`.
4. Update `GO_DEFAULT_VERSION` in `golang-values.mk`.
5. Stage and commit these additions.
6. Remove the previous version directory in a separate drop commit.
7. Open a pull request to main containing both commits.

## Adding a new major version in a stable branch

When a package in a stable branch requires a newer Go host toolchain:

1. Cherry-pick the new version commit from main.
2. Set `PKG_HOST_ONLY:=1` in the `Makefile` in a separate commit so only the
   host toolchain is built.
3. If the new version requires a newer bootstrap than the one used in stable,
   specify available version as a bootrstrap via `GO_BOOTSTRAP_VERSION`.
4. Open a pull request with that commit to the target stable branch.

## Upgrading to a patch release in main

1. Update the version and hashes in the Makefile and follow the commit format.
2. Open a pull request with that commit to main.

Do not run `golang-bump-packages.sh` on main.

## Upgrading to a patch release in a stable branch

If main and the stable branch have different Go versions:

1. Update older Go versions directly in the stable branch, then cherry-pick the
   newest version update commit from main.

If main and the stable branch have the same Go version:

1. Cherry-pick the version update commit from the corresponding branch/release.

In both cases, run `golang-bump-packages.sh` and include its resulting changes
in the pull request to the stable branch.

## Pinning a non-default Go version in a stable branch

When multiple Go versions exist in a stable branch, a consumer package can
request a specific major/minor toolchain in its `Makefile`:

```Makefile
PKG_BUILD_DEPENDS:=golang1.27/host
```
