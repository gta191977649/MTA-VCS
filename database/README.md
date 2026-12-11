# Default player databases

Git stores empty SQLite schemas in `defaults/`. Runtime `.db` files and SQLite
journals under `mods/deathmatch` are local to each server and ignored by Git.
The account resource's `auto-login.key` is also private and ignored.

Before starting a fresh checkout, run from the repository root:

```powershell
python -B database/initialize.py
```

This creates native MTA accounts, automatic login settings and phone scores,
house ownership, personal vehicles, and garage storage databases. Every table
starts empty; no default login or administrator password is provided. Register
accounts and configure administrator access on the destination server.

Existing database files are always preserved, including empty or invalid files.
Stop the server before setup or maintenance. To initialize another installation
with the same directory layout, pass `--root <installation-directory>`.
MTA and the gameplay resources also create their missing databases at startup.

Normal incremental deployments preserve the destination server's databases.
Do not copy local player databases or encryption keys into a GitHub checkout or
deployment package. Back up native accounts, gameplay databases, and the account
resource's encryption key together to preserve account ownership and saved login.

Removing a database from the current Git tree does not erase earlier commits.
