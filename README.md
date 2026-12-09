# Shared GitHub Actions

Reusable composite actions and workflows shared across our projects. Reference an
action from a step with `uses: gebruederheitz/actions/<action>@<ref>`, and a
[reusable workflow](#reusable-workflows) from a job with
`uses: gebruederheitz/actions/.github/workflows/<workflow>.yml@<ref>`.

## Actions

### Which action sets up my tools?

Use **`setup-tool-versions`**. It installs `php`, `nodejs` and `pnpm` from prebuilt
binaries in about 15 seconds, without a cache and without the Ubuntu apt mirrors,
and every other tool in `.tool-versions` with asdf, cached between runs.

Use **`cached-asdf`** only if you need the exact PHP patch version from
`.tool-versions` (see below). It compiles PHP on every cache miss, which takes
5 to 12 minutes and happens after each PHP or Node.js bump, on the first run on
`main` after a pull request (pull request caches aren't visible there), and whenever
GitHub has evicted the cache (after 7 days without use). `cached-asdf` is meant to be
retired once repositories have moved to `setup-tool-versions`.

### `setup-tool-versions`

Reads `.tool-versions` and installs each tool:

| Tool in `.tool-versions` | Installed with                                                            |
|--------------------------|---------------------------------------------------------------------------|
| `php`                    | [`shivammathur/setup-php`](https://github.com/shivammathur/setup-php)    |
| `nodejs`                 | [`actions/setup-node`](https://github.com/actions/setup-node)            |
| `pnpm`                   | [`pnpm/action-setup`](https://github.com/pnpm/action-setup) (pnpm 11+)   |
| anything else            | [asdf](https://asdf-vm.com/), cached (see below)                         |

`php`, `nodejs` and `pnpm` need exactly one numeric version (`8.4`, `8.4.16`);
anything else for them (`system`, `latest`, `ref:…`, several versions) fails the
action with an error pointing at the line, as does a tool listed twice. It can
optionally set up [go-task](https://taskfile.dev/), as `cached-asdf` does.

Unlike `cached-asdf`, this action **does not check out** the repository: run
`actions/checkout` before it. It never modifies `.tool-versions`.

#### Tools installed with asdf

Every other line of `.tool-versions` (e.g. `python`) is installed with asdf, exactly
as listed, and is skipped entirely (no asdf setup) when there is none:

- **Cache:** `~/.asdf/` is cached under a key made of the runner's OS, architecture
  and **OS release** (e.g. `ubuntu-26.04`) plus a hash of those lines. A change to any
  of them installs everything again; there is deliberately no prefix fallback, so a
  cached shim can never shadow a tool installed from a prebuilt binary. The cache is
  saved right after installing, so a later failing step doesn't discard it. The OS
  release is part of the key because compiled tools link against the system
  libraries: a PHP compiled on Ubuntu 24.04 doesn't start on 26.04.
- **Versions:** the action sets `ASDF_<TOOL>_VERSION` for the rest of the job, so the
  tools work in any directory, whatever `tool-versions-path` is.
- **System packages:** plugins that compile need the build dependencies they
  document; install missing ones with `apt-get` before this action. For example,
  asdf-python compiles Python 3.13 on `ubuntu-latest` in about 1.5 minutes, but
  without the `bz2` and `readline` modules unless `libbz2-dev` and
  `libreadline-dev` are installed first. Prefer adding a prebuilt installer for a
  tool to this action over relying on compiling it.

#### Falling back to asdf (opt-in)

By default a failing prebuilt install of `php`, `nodejs` or `pnpm` fails the action.
With `asdf-fallback: "true"` the tool is installed with asdf instead, with a
warning. For PHP that means compiling it (several minutes) after installing its
build dependencies with apt, so the job then depends on the Ubuntu mirrors again.

#### Inputs

| Name                 | Default          | Description                                                                 |
|----------------------|------------------|-----------------------------------------------------------------------------|
| `tool-versions-path` | `.tool-versions` | Path to the `.tool-versions` file.                                          |
| `php-extensions`     | `""`             | Passed to setup-php as `extensions`, e.g. `"intl, redis"`.                  |
| `php-ini-values`     | `""`             | Passed to setup-php as `ini-values`, e.g. `"memory_limit=1G"`.              |
| `php-coverage`       | `""`             | Passed to setup-php as `coverage`: `xdebug`, `pcov` or `none`.              |
| `asdf-fallback`      | `"false"`        | `"true"`: install `php`/`nodejs`/`pnpm` with asdf when the prebuilt install fails. |
| `asdf-version`       | `latest`         | The asdf version used for tools installed with asdf.                       |
| `setup-task`         | `"false"`        | Set to `"true"` to install go-task.                                         |
| `repo-token`         | `""`             | GitHub token passed to `go-task/setup-task` to avoid rate limiting.        |

#### Outputs

| Name           | Description                                                     |
|----------------|-----------------------------------------------------------------|
| `php-version`  | The installed PHP version, e.g. `8.4.27`.                       |
| `node-version` | The Node.js version from `.tool-versions`.                      |
| `pnpm-version` | The pnpm version from `.tool-versions`.                         |
| `asdf-tools`   | The `.tool-versions` lines installed with asdf, one per line.   |
| `asdf-cache-hit` | `true` when those were restored from the cache for the exact key. |

#### Usage

```yaml
- uses: actions/checkout@v7
- uses: gebruederheitz/actions/setup-tool-versions@v1
  with:
    setup-task: "true"
    repo-token: ${{ github.token }}
```

#### Things to know

- **PHP patch versions are not honoured.** setup-php only uses major.minor and
  installs the newest patch release it has a build for: `php 8.4.16` installs the
  current 8.4.x. The action then emits a warning naming both versions. Node.js and
  pnpm are installed exactly as listed.
- **PHP extensions:** setup-php's prebuilt PHP comes with most common extensions
  already enabled (including `gd`, `intl`, `redis`, `imagick` and Xdebug), so
  `php-extensions` is usually only needed to enable an extension that is missing or
  to disable one (`:xdebug`). Extensions are not read from `composer.json`; a missing
  one makes `composer install` fail with a platform requirement error. Set
  `php-coverage: none` to turn Xdebug off when you don't collect coverage, which
  speeds up tests and static analysis.
- **pnpm and `packageManager`:** if `package.json` also declares
  `"packageManager": "pnpm@…"` with a different version, `pnpm/action-setup` fails
  with "Multiple versions of pnpm specified". The same version is fine.
- **No apt:** on GitHub-hosted Ubuntu runners setup-php downloads a prebuilt PHP
  from GitHub instead of installing packages with apt, so an Ubuntu mirror or PPA
  outage doesn't break the setup. The test workflow checks this with every apt host
  blocked.

#### Migrating from `cached-asdf`

Add `actions/checkout` before the action if the job relied on `cached-asdf`'s
checkout, replace `cached-asdf` with `setup-tool-versions` (inputs `setup-task`,
`repo-token`, `tool-versions-path` and `asdf-version` carry over), and make sure a `packageManager` field in `package.json` names the same pnpm version as
`.tool-versions` (or remove it).

### `cached-asdf`

Installs [asdf](https://asdf-vm.com/) and every language listed in your
`.tool-versions`, caching the installed languages between workflow runs. It also
installs PHP build-time dependencies automatically when `.tool-versions` requests
PHP, and can optionally set up [go-task](https://taskfile.dev/).

The action checks out the repository itself and installs from the `.tool-versions`
in the repository root.

#### Caching

The installed languages (`~/.asdf/`) are cached under a key made of the runner's OS,
architecture and **OS release** (e.g. `Linux-X64-ubuntu-26.04-asdf-`) plus a hash of
all `.tool-versions` files in the repository. The OS release is part of the key
because compiled languages link against the system libraries: when `ubuntu-latest`
moved from 24.04 to 26.04, a cached PHP compiled on 24.04 failed to start with
`libxml2.so.2: cannot open shared object file`. Now the first run on a new release
compiles again. The cache is saved **right after the
languages are installed**, not at the end of the job, so a failing lint or test step
later in the job no longer throws away a fresh PHP compile. Nothing is saved when
the cache was restored for the exact key, or when installing failed.

When no exact entry exists, the most recent entry for the same OS release is restored instead
and asdf installs only what is missing. This is deliberate: after a Node.js bump the
previously compiled PHP is reused.

Keep in mind that GitHub only shares caches downwards: entries saved by a pull
request run are not visible to runs on `main`, and entries unused for 7 days are
evicted.

#### PHP build dependencies

When the cache is not an exact hit and `.tool-versions` requests PHP, the action
installs the Debian/Ubuntu packages needed to compile PHP with `apt-get`. The
package list is vendored in [`cached-asdf/php-build-deps.sh`](cached-asdf/php-build-deps.sh) instead
of downloading and running php-build's script at run time. apt's network waits are
bounded (1 retry and 15 s timeouts, as preset on GitHub's Ubuntu images, plus a
hard limit of 2 minutes for `apt-get update` and 5 minutes for `apt-get install`),
so an unreachable Ubuntu mirror fails the step within about 7 minutes instead of
hanging the job. A healthy run of the step takes well under a minute.

The list is exactly php-build's, with nothing added or removed:

- **Source:** the `debian|ubuntu)` branch of
  [`install-dependencies.sh`](https://github.com/php-build/php-build/blob/2fecc9da7425e66307fca0341267a239c4502d25/install-dependencies.sh)
  in php-build/php-build, copied at commit
  `2fecc9da7425e66307fca0341267a239c4502d25` (2026-05-07). The asdf PHP plugin
  compiles PHP with php-build.
- **No `libgd-dev`:** the list used to add it, because asdf-php configured PHP
  with `--with-external-gd` (GD linked against the system libgd) until its rewrite
  onto php-build (asdf-community/asdf-php@efb4ccdae2, 2026-11-05). The rewritten
  plugin builds GD from PHP's bundled copy; builds with and without the package
  were identical.

##### Updating the PHP build dependencies

1. Compare upstream's current script with the recorded commit:

   ```bash
   OLD=2fecc9da7425e66307fca0341267a239c4502d25
   NEW=$(gh api 'repos/php-build/php-build/commits?path=install-dependencies.sh&per_page=1' --jq '.[0].sha')
   echo "$NEW"
   diff \
     <(gh api "repos/php-build/php-build/contents/install-dependencies.sh?ref=$OLD" -H 'Accept: application/vnd.github.raw') \
     <(gh api "repos/php-build/php-build/contents/install-dependencies.sh?ref=$NEW" -H 'Accept: application/vnd.github.raw')
   ```

   Without `gh`, fetch both versions with
   `curl -fsSL https://raw.githubusercontent.com/php-build/php-build/<sha>/install-dependencies.sh`.
   No output from `diff` means nothing to do.
2. Replace the `packages` array in `cached-asdf/php-build-deps.sh` with the package
   names from the `apt-get install` command in the `debian|ubuntu)` branch, one per
   line, in upstream's order. The array is a plain copy of that list, so `diff`ing
   it against upstream's lines is a complete check. Changes to the other branches
   (RHEL, Arch, macOS) don't concern us; GitHub's Linux runners are Ubuntu.
3. Replace the recorded SHA (and date) with `$NEW` in the script's comment and in this
   section, in the same commit as the package changes.
4. Open a pull request: the "Test cached-asdf PHP build" workflow
   ([`.github/workflows/test-cached-asdf-php-build.yml`](.github/workflows/test-cached-asdf-php-build.yml))
   compiles every supported PHP minor version with the new list on `ubuntu-latest`.
   When PHP releases a new minor version or drops one, update its matrix too.

#### Inputs

| Name                 | Default          | Description                                                                                     |
|----------------------|------------------|-------------------------------------------------------------------------------------------------|
| `setup-task`         | `"false"`        | Set to `"true"` to install go-task.                                                             |
| `tool-versions-path` | `.tool-versions` | Path to the `.tool-versions` file inspected to decide whether PHP build-time deps are required. |
| `asdf-version`       | `latest `        | The version of asdf to install. Defaults to the latest stable version.                                |

#### Outputs

| Name        | Description                                                                          |
|-------------|--------------------------------------------------------------------------------------|
| `cache-hit` | `true` when the asdf cache was restored for the exact key and nothing was installed. |
| `cache-key` | The asdf cache key, e.g. `Linux-X64-ubuntu-26.04-asdf-<hash>`.                       |

> **Note:** GitHub Actions inputs are always strings, so boolean-like inputs are
> passed and compared as `"true"` / `"false"`.

#### Usage

```yaml
- uses: gebruederheitz/actions/cached-asdf@v1
  with:
    setup-task: "true"
```

### `composer-cache`

Caches Composer packages (the vendor directory and Composer's download cache,
`~/.cache/composer/files`) between workflow runs, keyed by `composer.lock`. When
`composer.lock` changed, the entry of an earlier `composer.lock` is restored and
`composer install` only fetches the difference. Pull requests also restore their
base branch's entries.

Comes in two forms that share one cache entry:

- **`composer-cache/restore` and `composer-cache/save`** restore before
  `composer install` and save right after it. Use them in jobs that run checks
  after the install: the packages are stored even when a check fails the job.
- **`composer-cache`** restores and saves in one step, like `actions/cache`. It
  saves at the end of the job, and only when the job succeeds.

Run `composer install` after a restore even on an exact hit. With a warm vendor
directory it only regenerates the autoloader, which also maps your own classes
when the classmap is optimized; a cached autoloader can point at files that no
longer exist.

#### Inputs

`composer-cache` and `composer-cache/restore`:

| Name          | Default  | Description                                          |
| ------------- | -------- | ---------------------------------------------------- |
| `vendor_path` | `vendor` | Path to the vendor directory Composer installs into. |

`composer-cache/save` takes no inputs; it saves the entry `composer-cache/restore`
restored earlier in the same job, and fails when there is none.

#### Outputs

| Name        | Description                                                                                                                         |
| ----------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `cache-hit` | `true` when the entry for the current `composer.lock` was restored, `false` when an older one was, empty when nothing was restored. |
| `cache-key` | `composer-cache/restore` only: the key `composer-cache/save` stores the packages under.                                             |

#### Usage

```yaml
- uses: gebruederheitz/actions/composer-cache/restore@v1
- run: composer install
- uses: gebruederheitz/actions/composer-cache/save@v1
- run: composer test # a failure here no longer discards the installed packages
```

`composer-cache/save` skips saving after an exact hit, so every job can use the
same three steps. The one-step form:

```yaml
- uses: gebruederheitz/actions/composer-cache@v1
- run: composer install
```

## Reusable workflows

Whole jobs for the CI of our PHP and WordPress libraries. A composite action can't
carry a matrix, a strategy or `continue-on-error`, so these are reusable workflows,
called as a job:

```yaml
jobs:
  test:
    uses: gebruederheitz/actions/.github/workflows/php-library-test.yml@v1
```

### PHP support policy

- **Default list:** `php-library-test` tests every PHP line the PHP project still
  supports ([active or security support](https://www.php.net/supported-versions.php)).
  The list is `DEFAULT_PHP_VERSIONS` in
  [`.github/workflows/php-library-test.yml`](.github/workflows/php-library-test.yml),
  the single source of truth; this README doesn't repeat it.
- **Moving on:** a line is dropped up to about a month before its end of life, and a
  new line is added once it is released. Until then it can run as a canary.
- **Library minimum:** a library's `require.php` starts at the oldest line of the
  default list. Raising it is a major release of the library.
- **Override:** a library may pass its own list with `php-versions`, e.g. to keep
  testing a line it still supports until its next major release.
- **The minimum check warns, it never fails.** The workflow reads the lower bound of
  `require.php` and adds a warning annotation when it differs from the oldest default
  line, or when the tested lines don't include it. When the default list drops a
  line, every library is affected at once; failing them all would force a major
  release of each before anything else could be merged. The warning instead marks
  the minimum raise as due in the library's next major release.

  The check reads `>=8.3`, `^8.3`, `~8.3`, `>=8.3 <9`, `8.3.*` and alternatives joined
  with `||`; anything else (`>8.2`, `*`) gets a warning that the minimum couldn't be
  read, instead of a guess.

To change the default list, edit `DEFAULT_PHP_VERSIONS`. When dropping its oldest
line, raise `require.php` of the fixture library
([`.github/fixtures/php-library/library/composer.json`](.github/fixtures/php-library/library/composer.json))
to the new oldest line in the same pull request; the self-test checks that the two
match. Release the change as a minor version.

### `php-library-test`

One plan job builds the matrix and runs the minimum check, then one job per row,
then a `Result` job:

1. checkout, `shivammathur/setup-php` (the row's PHP line, `coverage: none`,
   `tools: composer`), `go-task/setup-task`;
2. `composer-cache/restore`, `composer install`, `composer-cache/save` (before any
   WordPress switch, so the cache always holds the locked packages);
3. for WordPress versions other than `locked`:
   `composer require --dev --no-interaction --update-with-all-dependencies` with each
   of `wordpress-packages` pinned to `<version>.*`;
4. in the lowest-dependencies row (see below):
   `composer update --no-interaction --prefer-lowest --with-all-dependencies` on
   `lowest-packages`;
5. `task <test-task>`.

Canary rows run with `continue-on-error`: a failing canary shows as failed in the
run, but doesn't fail the workflow. They run on the first entry of
`wordpress-versions` only. A canary that is also a tested line runs as a regular row
only, and a line listed twice runs once.

**Lowest dependencies:** with `lowest-packages`, one more row tests the floors in
`composer.json`: those packages and their dependencies at the lowest versions it
allows, on the oldest tested PHP line and the first WordPress version.

**Required checks:** require `test / Result` (and `lint / Lint`) in branch
protection, not the rows. Rows are named after their PHP line, e.g.
`test / PHP 8.4, WordPress 6.4`, and the default list changes them: when it drops a
line, a required `test / PHP 8.3` would never report again and block every pull
request. `Result` fails when the plan or any row other than a canary failed.

#### Inputs

| Name                  | Default                            | Description                                                                                                      |
|-----------------------|------------------------------------|------------------------------------------------------------------------------------------------------------------|
| `php-versions`        | `""` (the default list)            | JSON array of PHP lines as strings, e.g. `'["8.4", "8.5"]'`. Replaces the default list.                         |
| `canary-php-versions` | `"[]"`                             | JSON array of PHP lines tested without blocking, e.g. `'["8.7"]'`.                                               |
| `wordpress-versions`  | `'["locked"]'`                     | JSON array of WordPress versions. `locked` keeps `composer.lock`; e.g. `'["locked", "6.4"]'` adds a 6.4 row per PHP line. |
| `wordpress-packages`  | `'["johnpbloch/wordpress-core"]'`  | JSON array of the packages pinned to the WordPress version, e.g. add `johnpbloch/wordpress` when the library requires it. |
| `lowest-packages`     | `"[]"`                             | JSON array of packages to test at their lowest allowed versions, e.g. `'["phpunit/phpunit"]'`. `[]`: no such row. |
| `test-task`           | `test`                             | The go-task task that runs the tests.                                                                            |
| `working-directory`   | `.`                                | The library's directory (`composer.json`, `Taskfile`), relative to the repository root.                         |
| `timeout-minutes`     | `30`                               | Timeout of each test job.                                                                                        |

PHP lines must be JSON strings: as a number, `8.10` would read as `8.1`. Malformed
inputs fail the plan job with an error naming the input.

#### Outputs

| Name           | Description                                                                                                 |
|----------------|-------------------------------------------------------------------------------------------------------------|
| `php-versions` | The PHP lines tested (JSON array), without the canaries.                                                    |
| `php-minimum`  | The line `require.php` starts at, e.g. `8.3`; empty when it couldn't be read.                              |
| `warnings`     | JSON array of the minimum check's warnings: `minimum-differs-from-default`, `minimum-not-tested`, `minimum-unknown`. |

### `php-library-lint`

Runs `task <lint-task>` on the versions pinned in the library's `.tool-versions`:
PHP with `shivammathur/setup-php` (`php-version-file`; setup-php takes the minor
line and installs its newest patch), Node.js with `actions/setup-node`
(`node-version-file`, npm cache) when `.tool-versions` lists `nodejs`, go-task, and
`composer install` between `composer-cache/restore` and `composer-cache/save`.

It uses the raw setup actions rather than `setup-tool-versions`, which doesn't
offer setup-node's npm cache.

The library needs a `.tool-versions` that lists `php`; without one the job fails
with an error saying so. When it lists `nodejs`, the `node-dependency-path` file
must exist, or setup-node fails; pass `""` for a library without an npm lock file.

#### Inputs

| Name                   | Default                  | Description                                                                                  |
|------------------------|--------------------------|----------------------------------------------------------------------------------------------|
| `lint-task`            | `lint`                   | The go-task task that runs the linters.                                                      |
| `node-dependency-path` | `package-lock.json`      | The npm lock file that keys the npm cache, relative to `working-directory`. `""`: no cache. |
| `working-directory`    | `.`                      | The library's directory (`composer.json`, `Taskfile`, `.tool-versions`).                    |
| `timeout-minutes`      | `15`                     | Timeout of the lint job.                                                                     |

### Usage

A PHP library:

```yaml
name: CI

on:
  push:
    branches: [main]
  pull_request:

permissions:
  contents: read

concurrency:
  group: ${{ github.workflow }}-${{ github.ref }}
  cancel-in-progress: true

jobs:
  test:
    uses: gebruederheitz/actions/.github/workflows/php-library-test.yml@v1

  lint:
    uses: gebruederheitz/actions/.github/workflows/php-library-lint.yml@v1
```

A WordPress library that tests with
[wp-test-support](https://github.com/gebruederheitz/wp-test-support), against the
locked WordPress and its minimum, with the lowest PHPUnit its `composer.json`
allows, and with the next PHP line as a canary:

```yaml
jobs:
  test:
    uses: gebruederheitz/actions/.github/workflows/php-library-test.yml@v1
    with:
      wordpress-versions: '["locked", "6.4"]'
      lowest-packages: '["phpunit/phpunit"]'
      canary-php-versions: '["8.7"]'

  lint:
    uses: gebruederheitz/actions/.github/workflows/php-library-lint.yml@v1
```

Libraries that require `johnpbloch/wordpress` as well as `johnpbloch/wordpress-core`
pass both in `wordpress-packages`.

The lint workflow expects the Node.js tooling at the repository root. An older
library that keeps it in `util/` points the npm cache there until it moves:

```yaml
  lint:
    uses: gebruederheitz/actions/.github/workflows/php-library-lint.yml@v1
    with:
      node-dependency-path: util/package-lock.json
```

### Versions and testing

The workflows are released with the actions (see [Releasing](#releasing)) and
referenced through the same tags, e.g. `@v1`. They call this repository's
composite actions at `@v1` as well: a reusable workflow can't refer to an action
at its own ref.

- **Callers on `@v1` follow the policy without a commit of their own:** each
  release that changes `DEFAULT_PHP_VERSIONS` adds or removes rows, and their check
  names, in every library at once. That is the point of the shared list, and why
  only `test / Result` should be a required check.
- **Pinning doesn't pin everything:** a caller that pins a workflow to `@vX.Y.Z` or a
  commit still gets the `composer-cache` actions at the current `@v1`.

[`.github/workflows/test-php-library-workflows.yml`](.github/workflows/test-php-library-workflows.yml)
calls both workflows by local path against the fixture libraries in
[`.github/fixtures/php-library/`](.github/fixtures/php-library/): the default and an
overridden list, the minimum warnings, the WordPress switch (with a small package
standing in for WordPress), a lowest-dependencies row, a canary, and the `Result`
check. The lint workflow runs against the root layout and, with
`node-dependency-path`, against a library with its Node.js tooling in `util/`. Its `plan` job runs the plan step against a table of `require.php`
constraints and inputs ([`check-plan.sh`](.github/fixtures/php-library/check-plan.sh)).
A canary that fails would leave a red check on every pull request, so the call that
proves a failing canary doesn't block (`failing-canary`) runs only weekly and by
hand. [`.github/workflows/actionlint.yml`](.github/workflows/actionlint.yml) lints
every workflow and the fixture scripts; run `task lint` for the same locally.

## Releasing

Releases are cut locally with [release-it](https://github.com/release-it/release-it)
via [go-task](https://taskfile.dev/). One-time setup:

```bash
npm install
export GITHUB_TOKEN=<a token with repo scope>   # used to publish the GitHub release
```

Before a release that touches the reusable workflows, run
"Test PHP library workflows" by hand (Actions → Run workflow) on `main`, so its
`failing-canary` jobs run too. Then:

```bash
task release
```

This prompts for the next semantic version (based on the current one), creates and
pushes the `vX.Y.Z` tag, publishes a GitHub release, and force-moves the floating
major tag (e.g. `v1`) to the new release so consumers pinned to `@v1` pick it up.

> Consumers pin to the major tag, e.g. `uses: gebruederheitz/actions/cached-asdf@v1`
> or `uses: gebruederheitz/actions/.github/workflows/php-library-test.yml@v1`.
> If moving the major tag ever fails after a release, re-run it manually:
> `task major-tag TAG=v1.2.0`.
