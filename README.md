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

## Build and restore

With Apple command line tools installed, run `make check`. Copy the built app to your
Applications folder before importing. The following commands assume a fresh installation.

```sh
mkdir -p "$HOME/Applications"
cp -R ".build/Steam Guard Codes.app" "$HOME/Applications/"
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

Compatibility references: [SDA](https://github.com/Jessecar96/SteamDesktopAuthenticator)
and [SteamAuth’s code generator](https://github.com/geel9/SteamAuth/blob/master/SteamAuth/SteamGuardAccount.cs).
