# xplayer

A local and network video player for iPhone and iPad, with nested folders and saved
playlists and favorites. Requires iOS 17 or later. Native SwiftUI / AVKit with MobileVLCKit for MKV, AVI, WebM, and MPEG-TS playback; no ads, accounts,
or analytics.

- Import MP4, M4V, MOV, MKV, AVI, WebM, TS, MTS, and M2TS videos or entire folder trees through Files.
- Finder transfers appear directly in Library; earlier imports remain in Videos.
- Create, move, rename, and delete folders; combine videos into playlists.
- Select multiple library files or folders and confirm batch deletion.
- Favorite videos and play direct HTTP/HTTPS video or HLS links; recent links stay on the device.
- Browse and play SMB (Mac, PC, NAS) and WebDAV shares; passwords are kept in the Keychain.
- Thumbnails, durations, sizes, and watch progress; sort by name, date added or modified, or size.
- Resume where you stopped; subtitles from SRT/WebVTT/ASS/SSA files or embedded tracks; switch audio language.
- Repeat or shuffle, background audio with lock-screen controls, Picture in Picture for both playback engines, and AirPlay for Apple formats.
- Rename videos (subtitle files follow) and share them through the system share sheet.
- Double-tap left/right to skip 15 seconds; adjust playback speed from 0.25× to 2×.
- Reorder playlists and play them in sequence using native playback controls.
- Read privacy, support, and license documents offline in Library → … → Help & About.

Apple codecs apply to native playback; MKV, AVI, WebM, and MPEG-TS use the bundled MobileVLCKit decoder.
DRM-protected content and website downloads are not supported.

This product includes software developed by Niels Provos. Portions of this
software are based in part on the work of the FreeType Team. Complete collected
dependency licenses are available offline in Help & About → Third-Party Licenses.
Release-specific source and relinking instructions are in
[docs/dependency-build.md](docs/dependency-build.md).
This software is based in part on the work of the Independent JPEG Group.

## Source and license

The native application is independently implemented and MIT-licensed. See
[LICENSE](LICENSE), [PROVENANCE.md](PROVENANCE.md),
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md), and [AppIcon.md](AppIcon.md).
The upstream SPlayer desktop project retains its original GPL license. This
application is not an official SPlayer release.

## Build and test

Requires Xcode, an iOS SDK, Python 3.12 or later, and an installed simulator runtime.
Run `python3 scripts/fetch-vlckit.py` once before opening the checked-in Xcode
project. The build script runs this automatically. It downloads the release-pinned MobileVLCKit 3.7.3 rebuild without ZVBI and verifies its SHA-256.
The extracted framework stays in ignored `Vendor/`. See
[decoder build and licensing](docs/dependency-build.md). XcodeGen is only needed after
editing `project.yml` (`xcodegen generate`). No Node dependencies are installed;
`package.json` holds the version and optional npm command aliases.

```sh
python3 scripts/verify-release.py
XPLAYER_SIMULATOR_ID='<simulator UUID>' scripts/build.sh test
scripts/build.sh build  # unsigned device build when no team is supplied
XPLAYER_TEAM_ID='<team ID>' XPLAYER_DEVICE_ID='<iPhone UDID>' scripts/build.sh install
XPLAYER_TEAM_ID='<enrolled team ID>' scripts/build.sh archive
XPLAYER_TEAM_ID='<enrolled team ID>' scripts/build.sh export
```

Build output goes into `build/`. Set `XPLAYER_BUILD_DIR` to isolate concurrent
simulator/device builds. App Store export needs a paid developer membership,
distribution signing, and a correctly configured App Store Connect record.
The export command only creates a local IPA; it does not upload or submit it.

## Privacy and support website

The app's bundled Markdown documents are the source of the public website:

```sh
python3 scripts/build-site.py
python3 scripts/verify-release.py --check-urls
```

Serve `docs/` with GitHub Pages. The intended URLs are:

- https://ilovefood2.github.io/xplayer/privacy.html
- https://ilovefood2.github.io/xplayer/support.html

These URLs must be live and checked before submission. Store metadata, review
notes, and remaining account-dependent steps are in `metadata/`.

## Moving from the development SPlayer build

The new bundle ID is `com.ilovefood2.xplayer`; iOS gives it a separate container.
Keep the old application until its files have been copied and verified. The
local migration helper in `scripts/migrate-device-library.py` copies the old
Documents and Application Support directories through an ignored local backup,
requires an empty destination, and never deletes the old app or its files.

Personal media and migration backups must never be committed or published.
