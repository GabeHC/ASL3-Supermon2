# ASL3-Supermon2

ASL3-Supermon2 restores Supermon2 on ASL3 (Debian 12 + PHP 8) with a thin compatibility wrapper.

## Installation

Option A: clone the repository.

```bash
git clone https://github.com/GabeHC/ASL3-Supermon2.git
cd ASL3-Supermon2
```

Option B: download only the installer script.

```bash
wget -O install.sh https://raw.githubusercontent.com/GabeHC/ASL3-Supermon2/main/install.sh
```

Run install.

```bash
sudo bash install.sh
```

Run verify.

```bash
sudo bash verify.sh
```

Run uninstall / rollback.

```bash
sudo bash uninstall.sh
```

Optional environment overrides:

- `SM2_SOURCE_URL`: alternate source URL for the upstream Supermon2 V2.0 script.
- `SM2_INSTALL_DIR`: install directory override (default: `/srv/http/supermon2`).
- `SM2_IGNORE_ENV_CHECK=1`: bypass strict ASL3/Debian/PHP checks.
- `SM2_AUTO_DIALOG=0`: disable prompt automation and run upstream prompts interactively.

## What the installer does

- Checks the platform (ASL3, Debian 12, PHP 8) unless bypassed.
- Downloads and runs the upstream Supermon2 V2.0 installer script.
- Installs Supermon2 under `/srv/http/supermon2`.
- Preserves and migrates existing runtime config and auth files.
- Preserves custom background/image directories across reinstalls.
- Applies PHP 8 compatibility fixes (`patches/php8-compat.sed` and short-tag conversion).
- Configures Apache Alias `/supermon2` with `DirectoryIndex index.php`, fixes permissions, and runs verification.

## Validation workflow

Use this repeatable validation loop after updates:

`git pull` → `uninstall` → `install` → `browser` → `verify`

## Notes

- This project does not redesign Supermon2.
- It keeps upstream behavior and adds only the compatibility layer needed for ASL3/PHP8.
