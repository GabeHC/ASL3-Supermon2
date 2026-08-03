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

- `DEFAULT_SM2_SOURCE_URL` in `install.sh`: the single default source URL used when no override is provided
- `SM2_SOURCE_URL`: optional explicit Supermon2 archive URL override for controlled testing
- `SM2_INSTALL_DIR`: target install directory (default: detected Apache document root + `/supermon2`)
- `SM2_IGNORE_ENV_CHECK=1`: bypass strict Debian/ASL checks

The installer does not try multiple URLs. Each run uses exactly one source URL: `SM2_SOURCE_URL` if set, otherwise `DEFAULT_SM2_SOURCE_URL`.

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
