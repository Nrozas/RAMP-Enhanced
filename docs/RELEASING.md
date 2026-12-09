# Experimental GitHub releases

Publishing to GitHub does not require Apple Developer Program membership. Developer ID signing and notarization are a separate future distribution route. Development builds are not represented as notarized releases.

Do not compile on behalf of the local maintainer unless requested. An existing user-built application can be packaged without recompilation:

```sh
python3 tools/package-experimental.py /absolute/path/to/RAMPEnhanced.app --out dist-app
```

The packager reads the actual version/build from Info.plist, verifies the existing signature, refuses private certificates/keys or runtime data inside the bundle, creates a ZIP and writes its SHA-256 checksum. It does not create, modify or sign an application.

Before publishing, check the exact application version in Xcode and in the built app. If the binary predates the repository import, say so explicitly in the prerelease notes rather than claiming that a newer source revision produced that binary. Test on a separate Gatekeeper-enabled Mac before declaring a stable release.

Create a GitHub **prerelease**, attach the ZIP and checksum, and describe macOS/CPU requirements, development signing, notarization status and known limitations. Never upload runtime directories, project files, database dumps, account credentials, CA private keys, signing private keys or local backups.

The initial 1.1.6 (11) binary was built locally before the source import. Releases from 1.1.9 onward are compiled from their tagged source revisions. The current 1.1.16 (21) build adds independent directory listings for localhost/vhosts, localhost HTTPS with a dedicated certificate and a home toolbar icon that follows the saved protocol and port. It retains the E+ application icon, System-language resolution with English fallback, Spanish coverage, unified port profiles and complete change inventory. Keep the application version/build, source tag and archive checksum together in each release.

The inherited signed-release workflow is manual-only and requires a suitable macOS/Xcode runner, Developer ID credentials, notarization credentials and fork-owned Sparkle keys. It must not be used until those are configured. The original upstream Sparkle key is not used by Enhanced. A future stable release should use Developer ID signing, Hardened Runtime and notarization, with the helper signed by the same team as the application.
