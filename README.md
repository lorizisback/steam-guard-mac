# Steam Guard Codes

Native, offline sign-in codes for existing Windows Steam Desktop Authenticator accounts.
Requires macOS 14 or later. This is an unofficial local utility. Valve recommends
[the Steam mobile app](https://help.steampowered.com/en/faqs/view/7EFD-3CAE-64D3-1C31).
Keeping both factors on the same computer reduces protection if that computer is compromised.

## Use

Open Steam Guard Codes and unlock with Touch ID or your Mac password. Select an account.
Sign in to the official Steam client and choose to enter a Steam Guard code. Type the
five characters, or use Copy code (⌘C). If little time remains, wait for the next code.
The clipboard is local to this Mac, but other local apps could read it. Use Lock (⌘L)
when done. Check automatic date and time if codes fail. The app cannot determine whether
Steam still recognises the backed-up authenticator.

## Download or build

On Apple Silicon, download the ZIP or DMG from GitHub Releases. Verify the download
against `SHA256SUMS.txt` with `shasum -a 256 FILE`. Open the disk image
or expand the ZIP, then copy Steam Guard Codes.app into your home Applications folder
(`~/Applications`). These builds are ad hoc signed and lack Apple notarisation.
macOS may block the first launch. Only open a build you trust.

To build from source instead, install Apple's command line tools and run these commands
for a fresh installation.

```sh
make check
mkdir -p "$HOME/Applications"
cp -R ".build/Steam Guard Codes.app" "$HOME/Applications/"
```

## Restore

After installing the app in `~/Applications`, run the following with your own backup.

```sh
"$HOME/Applications/Steam Guard Codes.app/Contents/MacOS/SteamGuardCodes" --restore "$HOME/Downloads/SDA.7z"
```

Use only your own trusted, unencrypted SDA archive. This importer supports the layout
with maFiles/manifest.json at the archive root, up to 32 numbered .maFile entries,
numeric Session.SteamID values and fully enrolled 20-byte keys. The Windows programs
are never run. The app reads each record in memory and stores only account names and
sign-in keys in one local login Keychain item named Steam Guard Codes. It verifies the
saved accounts and refuses to overwrite a different set. Rebuilding an ad hoc signed
app can trigger a Keychain access prompt. Only approve your own verified build.

Unlock gates the window, not all access to the login keychain. Lock also hides the
accounts on sleep or session switch. It does not revoke codes or erase the clipboard.
The original archive still contains sensitive data. Keep it private in encrypted storage.
No passwords, login sessions, trades, confirmations or account management are supported.

## Publish a release

From the tested commit, push a new tag in `vMAJOR.MINOR.PATCH` format, for example
`git tag v1.2.3 && git push origin v1.2.3`. GitHub Actions runs `make check` on Apple
Silicon, verifies the architecture, then publishes a ZIP, DMG and SHA-256 checksums.
Each tag must be new. Branch pushes and prerelease suffixes do not trigger publication.

Compatibility references: [SDA](https://github.com/Jessecar96/SteamDesktopAuthenticator)
and [SteamAuth’s code generator](https://github.com/geel9/SteamAuth/blob/master/SteamAuth/SteamGuardAccount.cs).
