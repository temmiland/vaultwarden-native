# Feature status

This is an unofficial early preview without an independent security audit. "Supported" means the
feature is implemented, not that it was tested on every device or server version. Security-relevant
limits are listed in the [README](../README.md#scope-and-important-limits).

## Supported

- **Server and login:** custom HTTPS servers, master password, TOTP as second factor
- **Unlock:** password, PIN and biometrics
- **Vault:** sync, search, filters and details; editors for logins, cards, identities, secure notes
  and SSH keys; attachments; password generator; TOTP codes
- **Sends:** text and files
- **AutoFill:** passwords, TOTP codes and passkeys on iOS, iPadOS and macOS
- **macOS:** menu bar item, quick access (⌃⌥⌘V) and start at login

## Limits

- Password and TOTP suggestions above the keyboard use base-domain rules only. Host, exact, prefix,
  regex and never rules apply in the AutoFill picker.
- Saving and updating passwords from AutoFill needs iOS or iPadOS 26.2 or later. macOS offers no such
  request to extensions, so use the editor in the app there.
- Passkeys with a signature counter are not offered, because using one requires a vault write that the
  extension does not support.
- The AutoFill unlock ends when you lock the app, after a restart or with the configured timeout. On macOS it also ends when the
  last running app or extension process ends, and when the Mac sleeps, the screen locks or the user is
  switched.
- Vaultwarden 1.37.5 has no endpoint for revoking a single device. The app reports the failure and
  keeps the device in the list.
- Items that require a master password re-prompt cannot reveal, change or fill their secrets.
- Items with unknown fields are read-only.

## Not supported

Second factors other than TOTP, multiple accounts, an offline vault in the main app, background sync,
unlocking inside the AutoFill extension and administration features.
