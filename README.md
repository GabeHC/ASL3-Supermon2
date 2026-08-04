# ASL3-Supermon2

## Project purpose

ASL3-Supermon2 restores the original Supermon2 on AllStarLink 3 (Debian 12 + PHP 8) with minimal changes.

This project does not rewrite Supermon2. It follows the original installation procedure, then applies only compatibility fixes needed for modern ASL3 systems.

## Design Philosophy

This project intentionally does not modify the upstream Supermon2 installer.

The wrapper only:

- Detects ASL3 / Debian 12
- Applies known PHP 8 compatibility fixes
- Installs Supermon2 at `/srv/http/supermon2`
- Publishes it through an Apache Alias
- Reuses existing authentication/config/assets from a prior install
- Verifies installation

All other installation logic remains the responsibility of the official Supermon2 installer.

**That directory is created by the official Supermon2 installer, not by this project.**

## Supported systems

- AllStarLink 3
- Debian 12
- Apache on Debian
- PHP 8.x

## Installation flow

The installer mirrors the official Supermon2 V2.0 flow:

1. Detect ASL3, Debian version, PHP version, and Apache document root.
2. Download the upstream V2.0 installer script.
3. Run the upstream script directly (`./supermon2-V2.0.tar`) and auto-answer the observed yes/no prompts.
4. Install files to `/srv/http/supermon2`.
5. Reapply existing `.htpasswd`, `allmon.ini`, and custom image/background assets when present.
6. Apply PHP 8 compatibility fixes.
7. Configure Apache Alias `/supermon2` with `DirectoryIndex index.php`.
8. Fix file permissions.
9. Run verification.
10. Save install metadata and backup information.

Run install:

```bash
sudo bash install.sh
```

Optional environment overrides:

- `SM2_SOURCE_URL`: alternate single source URL for the Supermon2 V2.0 installer script.
- `SM2_INSTALL_DIR`: install directory override (default: `/srv/http/supermon2`).
- `SM2_IGNORE_ENV_CHECK=1`: bypass strict ASL3/Debian/PHP checks.
- `SM2_AUTO_DIALOG=0`: disable prompt automation and run upstream prompts interactively.

## ASL3 compatibility changes

Compatibility changes are applied as a thin layer in this project, not by editing upstream tar contents:

- Apache integration:
	- Install path is `/srv/http/supermon2`.
	- Apache serves the app through `Alias /supermon2 /srv/http/supermon2`.
	- `DirectoryIndex index.php` is set for the Supermon2 directory.
	- Existing `.htpasswd`, `allmon.ini`, and custom image/background assets are preserved across reinstalls.
- PHP 8 compatibility:
	- Convert deprecated string offset syntax from `$var{0}` to `$var[0]`.
	- Convert short PHP open tags to `<?php`.
- File permissions:
	- Directories set to `755`, files to `644`, and group-readable for `www-data` when present.

Patch files:

- `patches/php8-compat.sed`

## Verification

Run verification:

```bash
sudo bash verify.sh
```

Optional install directory:

```bash
sudo bash verify.sh --install-dir /srv/http/supermon2
```

Verification checks:

- PHP syntax
- required files
- Apache Alias and `DirectoryIndex index.php`
- permissions
- AMI configuration (when present)

## Uninstall / rollback

```bash
sudo bash uninstall.sh
```

`uninstall.sh` restores the latest backup created by `install.sh`.

## Release notes

### V1.1

- Migration now matches an existing Supermon runtime installation by default.
- Runtime config source precedence now favors legacy Supermon at `/var/www/html/supermon` before prior Supermon2 files.
- Migrates runtime files used by Supermon2:
	- `.htpasswd` to install root
	- `allmon.ini` to `user_files/allmon.ini`
	- `favorites.ini` to `user_files/favorites.ini`
	- `global.inc` to `user_files/global.inc`
- Preserves custom image/background directories across reinstalls.
- Installer creates `/srv/http` parent path before invoking upstream script (no `/srv/http` symlink).
- Apache alias install model remains `/supermon2 -> /srv/http/supermon2` with `DirectoryIndex index.php`.

Validated on host `10.0.0.24` with loop:

1. `ssh pi@10.0.0.24`
2. `sudo su -`
3. `git pull`
4. `bash uninstall.sh`
5. `bash install.sh`
6. Browser check of `/supermon/` and `/supermon2/`
