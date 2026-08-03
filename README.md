# ASL3-Supermon2

ASL3-Supermon2 is a lightweight installer project that restores the original Supermon2 on AllStarLink 3 (Debian 12 / PHP 8).

This project is not a framework, not a rewrite, and not a replacement for Supermon2. It only automates install, compatibility patching, verification, and rollback.

## Supported systems

- AllStarLink 3 hosts
- Debian 12
- Apache + PHP 8.x

## Installation

Run from the project directory:

```bash
sudo bash install.sh
```

Optional environment overrides:

- `SM2_SOURCE_URL`: required explicit Supermon2 archive URL (single source used for the run)
- `DEFAULT_SM2_SOURCE_URL` in `install.sh`: optional fallback if you decide to pin one manually
- `SM2_INSTALL_DIR`: target install directory (default: detected Apache document root + `/supermon2`)
- `SM2_IGNORE_ENV_CHECK=1`: bypass strict Debian/ASL checks
- `SM2_AUTO_DIALOG=1`: auto-handle upstream `dialog`/`read` prompts (default: enabled)

The installer does not try multiple URLs. Each run uses exactly one source URL: `SM2_SOURCE_URL` if set, otherwise `DEFAULT_SM2_SOURCE_URL`.
When auto dialog handling is enabled, upstream prompt invocations are logged to `.../extracted/dialog-prompts.log` in the installer temp workspace.

## Verification

```bash
sudo bash verify.sh
```

Optional:

```bash
sudo bash verify.sh --install-dir /var/www/html/supermon2
```

## Uninstall / rollback

```bash
sudo bash uninstall.sh
```

`uninstall.sh` restores the latest backup created by `install.sh`.
