# RAMP Enhanced

Community fork of [Tyron s.r.o.'s RAMP](https://github.com/Tyron-s-r-o/ramp), a native macOS local development stack. This fork adds configurable port profiles, a selectable localhost folder, private-network access and per-project HTTPS.

**Experimental software — macOS 27 or later, Apple Silicon (arm64).** The first downloadable build is a development build, not a Developer ID signed/notarized distribution. Keep backups before importing existing installations. This project is independent of the original maintainers.

## Download

Download the application ZIP and its SHA-256 checksum from [GitHub Releases](https://github.com/Nrozas/RAMP-Enhanced/releases). The ZIP filename and release notes identify the actual application version and build number. The source branch can be newer than the existing binary; check the release notes.

Extract the ZIP and move `RAMPEnhanced.app` to Applications. macOS may require explicit approval under System Settings → Privacy & Security because this experimental build is not notarized. Do not disable Gatekeeper globally. If macOS refuses the development build on your computer, build from source instead and report the exact error.

The app downloads the stack services separately from the upstream `getramp.net` manifest and verifies their checksums. These service binaries are not included in the application ZIP. Their availability and licensing remain separate from this fork; see [third-party licenses](THIRD_PARTY_LICENSES.md).

## Changes from original RAMP

Read the [complete list of Enhanced changes (Spanish)](CAMBIOS-COMPLETOS-RAMP-ENHANCED.md), including the customizable localhost folder, languages, ports, HTTPS, LAN, domain permissions, migration and distribution. The [comparison and published-release information](CAMBIOS-RESPECTO-A-RAMP.md) includes direct download links and migration limitations. RAMP Enhanced is developed by [Nrozas](https://github.com/Nrozas), with credit to the original RAMP authors preserved.

## Features

- Optional directory listing for localhost and each vhost: show files without an index, or return HTTP 404 when disabled.
- Independent HTTPS switch for localhost; the home toolbar icon follows its saved protocol and profile port.

- HTTP/MySQL/Redis profiles: standard `80 / 3306 / 6379`, alternative `8080 / 13306 / 16379`, or custom ports.
- HTTPS follows the port profile automatically: `443` for standard, `8443` for alternative, or an editable port in Custom. All four ports are validated and saved together.
- Separate LAN and HTTPS settings sections. LAN permissions and certificate trust remain independent of the port profile.
- Vhosts, PHP selection, project grouping, database tools and service management inherited from RAMP.
- Choose a custom localhost folder in Settings, with an optional verified copy that preserves the original and rebases nested project roots.
- System language selection follows supported macOS preferences, with English fallback. English, Spanish and Slovak can also be selected explicitly.
- Finder opens the exact document root configured for a vhost.
- Automatic local domain mapping in a dedicated `# RAMP ENHANCED BEGIN/END` hosts block. The original RAMP block is preserved.
- Dedicated, code-signature-pinned hosts helper. Persistent approval requires a valid team-signed application/helper and macOS approval. If unavailable, domain updates use the per-operation administrator prompt.
- Local HTTPS certificates and a private CA. Trusting the public CA certificate is a separate, explicit action. Private keys never belong in the repository or release ZIP.

Enhanced keeps its runtime under `~/Library/Application Support/RAMPEnhanced` and its logs under `~/Library/Logs/RAMPEnhanced`. The original RAMP data remains separate. Two installations cannot use the same TCP ports at the same time.

## Import from original RAMP

The included importer is intentionally conservative: it requires the exact same MySQL version and no existing project databases in Enhanced. It preserves project files in their original folders, imports vhost settings and offline MySQL/Redis data, and keeps the previous Enhanced data/configuration as a rollback backup. Existing Enhanced vhosts are retained; domain conflicts stop the import.

First inspect the proposed import:

```sh
python3 tools/migrate-ramp.py
```

Quit **both** applications and stop all their services, then apply:

```sh
python3 tools/migrate-ramp.py --apply
```

The importer uses APFS copy-on-write clones and compares file SHA-256 hashes before changing the destination. It refuses to overwrite an existing destination project database and does not migrate a saved remote-connection vault automatically. Backups and `RESTORE.txt` are under the Enhanced runtime's `backups/ramp-import-*` directory. Do not delete the original RAMP installation until your projects and databases have been checked in Enhanced.

This is an offline physical import for matching MySQL versions, not a general MySQL upgrade tool or an independent backup against disk failure. Projects may still contain explicit database socket paths, credentials or URLs that require updating.

## Build from source

Open `app/RAMP.xcodeproj` in Xcode 27 with the macOS 27 SDK, select scheme **RAMP** and your own Apple development team for the app, CLI and helper. The product is `RAMPEnhanced.app`. Dependencies are resolved through Swift Package Manager. Source builds require a suitable Mac and Xcode; this project does not build on Windows or Linux.

For a local ad-hoc build you can override signing, but the persistent privileged helper will be unavailable. Never weaken the helper's peer-signature checks to accommodate an unsigned build.

Automatic upstream app updates are disabled. The fork must use its own signing keys before enabling an update feed. GitHub workflows are manual-only; pushing source does not start a build or publish a release.

## Release maintainers

See [experimental release packaging](docs/RELEASING.md). The current source and published experimental build are **1.1.16 (21)**. The earlier **1.1.6 (11)** experimental binary is retained in release history. Check the version/build in Settings when reporting an issue.

## License and attribution

The application source is distributed under the [MIT License](LICENSE), preserving the original copyright notice. The original project and its contributors are credited above. Bundled/downloaded components have their own licenses; see [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) and `build/licenses/`.
