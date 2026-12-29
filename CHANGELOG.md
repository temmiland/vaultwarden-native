# Changelog

## 0.1.0

First release, as source code only. This is an early preview without an independent security audit.

### Vault

- Sign in to your own HTTPS server with a master password and, if enabled, a TOTP code.
- Unlock with password, PIN or biometrics.
- Browse, search and filter your vault, and edit logins, cards, identities, secure notes and SSH keys.
- Generate passwords and TOTP codes.
- Upload, download and delete attachments.
- Create, edit and delete text and file Sends.

### AutoFill

- Fill passwords, TOTP codes and passkeys on iOS, iPadOS and macOS.
- Register new passkeys.
- Save new passwords and update existing logins on iOS and iPadOS 26.2 or later.

### macOS

- Menu bar item, quick access with ⌃⌥⌘V and start at login.
- The vault locks when the Mac sleeps, the screen locks or the user is switched.

### Security

- Vault encryption uses the Bitwarden SDK.
- Keys and tokens are stored in the system Keychain, only on this device and only while it is unlocked.
- New PINs need at least 6 characters.
- Items with fields the app does not know are read-only, so no data is lost.
- No telemetry.

See [feature status](Docs/FeatureStatus.md) and the
[known limits](README.md#scope-and-important-limits).
