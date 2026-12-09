# Player accounts

`account` uses native MTA accounts, so house, vehicle, garage and mission ownership
continue to use the existing account identity. `leeds_engine` starts it after
`samp` and before gameplay resources. No account or gameplay data is migrated.

## Commands and dialogs

- `/account`: open the SA-MP account dialog. Guests can log in or register.
  Dialog login uses the current player nickname as the account name and asks
  only for the password.
  Signed-in players can inspect their account, configure automatic login,
  change their password, or log out. Dialogs are rendered by `frontend` through
  `samp`; all other messages use `exports.frontend`.
- `/register <account> <password>`: register a native account and sign in.
  Use the dialog for passwords containing spaces. Account names accept 1–64
  bytes without whitespace or control characters. Passwords accept 1–30 bytes,
  matching MTA's limit; `*****` and NUL bytes are rejected.
- `/login <account> <password>` and `/logout`: MTA's existing built-in commands
  remain available. The built-in login does not expose its password to scripts;
  open `/account`, choose automatic login, then remember this device and verify
  the password once. The resource does not intercept command arguments.

Automatic login is enabled by default. A successful dialog login or registration
remembers the current server-reported serial unless the account has explicitly
disabled this setting. Each account remembers one device, and each serial
remembers one account. A successful login on a new device replaces old bindings.
Disabling automatic login or explicitly logging out removes the saved credential.
Logging in again respects the saved enabled/disabled preference.

Account information shows the account name and ID, session login method,
automatic login preference, and whether this device or another device is saved.
Full serials and passwords are never displayed. Restarting the resource preserves
saved credentials but does not log in existing connected players.
The automatic login settings dialog has a `Current state` column showing the
remembered device and the live On/Off preference. Select a setting and choose
Change: the device row verifies and replaces the binding, while the preference
row enables or disables automatic login.

## Storage and permissions

MTA's `logIn` requires the original password. The resource encrypts saved
credentials with RSA-2048 OAEP using MTA's `encodeString` and `decodeString`.
`accounts.db` contains account IDs, preferences, serials, and base64 ciphertext.
`auto-login.key` contains the server's private/public key pair. Neither file is
declared for download or tracked in Git. Keep both private and back them up
together: access to both permits decryption. Plaintext passwords are held only
while processing the login or the current dialog flow, never logged or placed
in element data. Dialog flows expire after two minutes of inactivity.

A missing or invalid key revokes all remembered credentials before generating a
replacement; manual login remains available. Storage or encryption failures do
not change native account passwords. Password changes through the dialog refresh
the saved credential when enabled. External password changes invalidate the
saved credential on the next join. An occupied account is never disconnected;
automatic login reports the conflict and keeps the binding.

`meta.xml` requests only `function.addAccount` and `function.setAccountPassword`.
The repository ACL grants these to `resource.account` through `PlayerAccounts`.
For an independent installation, grant those two rights without assigning the
resource to Admin. Login and verification failures are limited per player and
serial: five failures in 30 seconds suspend further attempts for 60 seconds.
MTA separately enforces its native login protections and serial authorization.

## Acceptance checks

Use an isolated loopback server and a real MTA client with a temporary Lua probe,
as specified by the repository instructions. Verify registration, native login,
masked password entry, cancellation, account information, password changes,
logout, enable/disable persistence, reconnect, and server/resource restart.
Exercise occupied accounts, expired credentials and lost keys. Simulate multiple
serials in logic tests; a single real client cannot prove multi-device behavior.
Keep test controls and credentials out of production resources and retain only
sanitized screenshots/log evidence in the repository.
