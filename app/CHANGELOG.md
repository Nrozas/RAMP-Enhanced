# RAMP Enhanced changelog

Sections are copied verbatim into the Sparkle release notes (`app/scripts/release-app.sh` takes the
`## <version>` block) and the GitHub release. Newest first.

## 1.1.16

- Independent HTTPS switch/save for localhost, with a dedicated localhost certificate issued by the existing local CA.
- Localhost toolbar and database tool URLs follow HTTPS and the selected profile port when enabled. HTTP remains available; vhost HTTPS settings remain independent.

## 1.1.15

- Show the localhost toolbar link as a house icon, retaining its accessible label and URL tooltip.

## 1.1.14

- Added a localhost link before the main toolbar start/stop controls, using the configured HTTP port.

## 1.1.13

- Independent, persistent directory-listing switches for localhost and each vhost, including HTTPS. Disabled by default.
- Existing index.php/index.html retain priority; missing indexes return HTTP 404 when listing is disabled. Hidden files are excluded from listings.

## 1.1.12

- System language follows the ordered supported macOS preferences and falls back to English, independently of the inherited Slovak source catalog.
- Added Spanish to the language picker, completed English/Spanish catalog coverage and localized Enhanced settings feedback.
- Preserve legacy explicit language choices and refresh System selection on each launch. Interface language changes still require a restart.
- Added a complete change inventory covering the custom localhost folder and all Enhanced features, tools and distribution changes.

## 1.1.11

- Port profiles now validate and save HTTP, HTTPS, MySQL and Redis together; HTTPS follows 443/8443 automatically, with custom editing in the same section.
- About identifies Enhanced development by Nrozas, links the repository, downloads, comparison document and Issues, and preserves attribution to original RAMP / Tyron s.r.o.
- Experimental build status is explained in the application and comparison documentation. About additions are localized in Slovak, English and Spanish.
- Added `CAMBIOS-RESPECTO-A-RAMP.md` with feature differences, migration limitations, direct release downloads and experimental-distribution information.

## 1.0.0

- First public release: Apache, PHP 7.3 / 8.1–8.5, MySQL 8.4 / 9.7, Redis, phpMyAdmin, on-demand Elasticsearch.
- Vhosts with automatic /etc/hosts management (privileged helper).
- Service updates via the signed binaries manifest; app updates via Sparkle.
