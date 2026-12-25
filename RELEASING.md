# Releasing First Bell

## Before the first release

1. Back up the signing folder, see below.
2. Create the empty repository `digi2303/first-bell` on GitHub and push `main`.
3. In the repository, open Settings, Pages, and choose GitHub Actions as the source.

## Every release

1. Raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/FirstBell.xcconfig`. The second one is a whole number that must always grow.
2. Write `notes/<version>.md`. People see it in the update window.
3. Commit, then run:

   ```bash
   scripts/release.sh
   ```

   It checks for leaked keys, runs all tests, builds for Apple silicon and Intel, signs, makes the DMG and writes the update feed `appcast.xml` next to it. It publishes nothing. The first time, your Mac asks whether Terminal may control Finder. This is for the layout of the DMG.

4. Open the DMG from `~/Library/Caches/FirstBellRelease/<version>` and try the app.
5. Publish the files first, then the feed. The other way round, people would be offered an update that is not there yet.

   ```bash
   version=1.0
   ```

   ```bash
   gh release create "v$version" ~/Library/Caches/FirstBellRelease/$version/*.dmg --target main --title "First Bell $version" --notes-file "notes/$version.md"
   ```

   ```bash
   cp ~/Library/Caches/FirstBellRelease/$version/appcast.xml site/ && git add site/appcast.xml && git commit -m "Publish $version" && git push
   ```

The website is published on its own when something in `site` changes.

## The signing folder

`~/First Bell Signing` was made once with `scripts/make_signing_identity.sh`. It holds:

| File | What it is |
|---|---|
| `certificate.p12`, `certificate.pem` | The certificate `First Bell Self Signed`, valid until December 2046 |
| `password.private` | The password of the certificate and the keychain |
| `signing.keychain-db` | A separate keychain with the certificate. The normal keychain is not used |
| `update-key.private` | The Sparkle key that signs updates |
| `update-key-public.txt` | The public half, also in `Config/FirstBell.xcconfig` |

**Back it up now.** Copy the whole folder to an encrypted USB stick or into a password manager, in two places. Never put it in the repository, in a chat or in an unprotected cloud folder. Anyone who has it can make updates that look like yours.

**If it is lost,** no installed copy of First Bell can be updated any more. People have to download the new version by hand, and macOS asks for the Mail permission again. Their data stays.

**If someone else has it,** stop using it, make a new one, publish a new version and tell people on the website to download it by hand.

## Moving to a paid Apple Developer account

1. In `scripts/sign_app.sh`, use the Developer ID certificate, add `--options runtime --timestamp`, give the app the entitlement `com.apple.security.automation.apple-events`, and change the expected signature at the end.
2. Notarize the DMG with `notarytool` and staple it before the feed is made.
3. Keep the bundle ID and the Sparkle key. Sparkle accepts the new certificate because the update is still signed with the same key.

People get one new question for the Mail permission, because the app has a new identity. The Open Anyway step goes away.
