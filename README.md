# Steam Guard Codes

Native, offline sign-in codes for existing Windows Steam Desktop Authenticator accounts.
Requires macOS 14 or later. This is an unofficial local utility. Valve recommends
[the Steam mobile app](https://help.steampowered.com/en/faqs/view/7EFD-3CAE-64D3-1C31).
Keeping both factors on the same computer reduces protection if that computer is compromised.

## Download or build

On Apple Silicon, download the ZIP or DMG from [GitHub Releases](https://github.com/lorizisback/steam-guard-mac/releases/latest). Verify the download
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

## Import or add accounts

1. Choose **Import backup…** on the lock screen or **Manage → Add accounts…** while unlocked.
2. Click **Choose backup…** and select one of the following from your own unencrypted backup.
   - A ZIP or 7z archive with `maFiles/manifest.json` at its root
   - The `maFiles` folder containing `manifest.json` and the numbered account files
   - One or more `.maFile` files selected together
3. Check the account count. Click **Import and unlock** and confirm with Touch ID
   or your Mac password. The app opens your codes after verifying the saved accounts.

You can import more backups later. New accounts appear after the saved ones.
The app skips matching accounts, even if the name has different capitalisation.
If a saved name has a different sign-in key, the whole import stops without saving
any changes. Select only the new files to continue.

You can save up to 32 accounts in total. The importer requires enrolled accounts
with numeric `Session.SteamID` values and 20-byte keys.

## Remove an account from this Mac

Keep a working backup or another way to sign in before removing an account.

1. Unlock the app and select the account you want to remove.
2. Choose **Manage → Remove account…** and check the name in the confirmation.
3. Click **Remove** and confirm with Touch ID or your Mac password.

This removes only the selected sign-in key and name from this Mac's Keychain.
Steam Guard stays active on Steam. Your backup files and other accounts stay intact.
If another copy of the app is open, lock it to clear its in-memory codes.
Removing the last account returns you to the lock screen. You can reimport it later.

## Use

Open Steam Guard Codes and unlock with Touch ID or your Mac password. Select an account.
Sign in to the official Steam client and choose to enter a Steam Guard code. Type the
five characters, or use Copy code (⌘C). If little time remains, wait for the next code.
The clipboard is local to this Mac, but other local apps could read it. Use Lock (⌘L)
when done. Check automatic date and time if codes fail. The app cannot determine whether
Steam still recognises the backed-up authenticator.

## Privacy

The app reads the selected records locally and stores only account names and sign-in
keys in one login Keychain item named Steam Guard Codes. It never runs Windows programs.
After an update, macOS may ask for Keychain access again. Only approve a build you trust.

Unlock gates the window, not all access to the login keychain. Lock also hides the
accounts on sleep or session switch. It does not revoke codes or erase the clipboard.
The original archive still contains sensitive data. Keep it private in encrypted storage.
The app does not handle passwords, login sessions, trades or confirmations.

Compatibility references: [SDA](https://github.com/Jessecar96/SteamDesktopAuthenticator)
and [SteamAuth’s code generator](https://github.com/geel9/SteamAuth/blob/master/SteamAuth/SteamGuardAccount.cs).
