# ASL3-Supermon2

## Project purpose

ASL3-Supermon2 restores the original Supermon2 on AllStarLink 3 (Debian 12 + PHP 8) with minimal changes.

This project does not rewrite Supermon2. It follows the original installation procedure, then applies only compatibility fixes needed for modern ASL3 systems.

## Design Philosophy

This project intentionally does not modify the upstream Supermon2 installer.

The wrapper only:

- Detects ASL3 / Debian 12
- Applies known PHP 8 compatibility fixes
- Provides temporary compatibility where required
- Verifies installation

All other installation logic remains the responsibility of the official Supermon2 installer.

**That directory is created by the official Supermon2 installer, not by this project.**

## Supported systems

- AllStarLink 3
- Debian 12
- Apache on Debian (`/var/www/html`)
- PHP 8.x

## Installation flow

The installer mirrors the official Supermon2 V2.0 flow:

1. Detect ASL3, Debian version, PHP version, and Apache document root.
2. Download the upstream V2.0 installer script.
3. Run the upstream script directly (`./supermon2-V2.0.tar`) and auto-answer the observed yes/no prompts.
4. Apply ASL3 compatibility patches.
5. Fix file permissions.
6. Run verification.
7. Save install metadata and backup information.

Run install:

```bash
sudo bash install.sh
```

Optional environment overrides:

- `SM2_SOURCE_URL`: alternate single source URL for the Supermon2 V2.0 installer script.
- `SM2_INSTALL_DIR`: install directory override (default: detected docroot + `/supermon2`).
- `SM2_IGNORE_ENV_CHECK=1`: bypass strict ASL3/Debian/PHP checks.
- `SM2_AUTO_DIALOG=0`: disable prompt automation and run upstream prompts interactively.

## ASL3 compatibility changes

Compatibility changes are applied as a thin layer in this project, not by editing upstream tar contents:

- Debian 12 / Apache path compatibility:
	- Temporary runtime compatibility for upstream `/srv/http` assumptions.
	- Installer behavior: if `/srv/http` does not exist, a temporary `/srv/http -> <Apache parent>` symlink is created for the run and removed during cleanup.
	- Safety behavior: if `/srv/http` already exists before install, installer does not delete or replace it.
	- Normalization to ASL3 web paths under `/var/www/html`.
- PHP 8 compatibility:
	- Convert deprecated string offset syntax from `$var{0}` to `$var[0]`.
	- Convert short PHP open tags to `<?php`.
- File permissions:
	- Directories set to `755`, files to `644`, and group-readable for `www-data` when present.

Patch files:

- `patches/php8-compat.sed`
- `patches/asl3-compat.sed`

## Verification

Run verification:

```bash
sudo bash verify.sh
```

Optional install directory:

```bash
sudo bash verify.sh --install-dir /var/www/html/supermon2
```

Verification checks:

- PHP syntax
- required files
- Apache configuration
- permissions
- AMI configuration (when present)

## Uninstall / rollback

```bash
sudo bash uninstall.sh
```

`uninstall.sh` restores the latest backup created by `install.sh`.
