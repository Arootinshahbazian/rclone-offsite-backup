# rclone-offsite-backup

A small, readable Bash script for **off-site server backups with [rclone](https://rclone.org/)**: it dumps databases, archives web files, optionally encrypts them with GPG, uploads to any rclone remote (S3, Backblaze B2, Google Drive, SFTP…), verifies the upload and prunes old copies.

Written from real hosting work. Full explanation in the article:
**[Off-Site Backups with rclone: Safely Syncing Files to Cloud Storage](https://arootinshahbazi.com/en/rclone-offsite-backup-sync-en/)**

## Features

- `mysqldump --single-transaction` for consistent InnoDB dumps without locking the site
- `nice` / `ionice` so the backup doesn't slow down live sites
- Optional GPG encryption with a **public key only** on the server ([why](https://arootinshahbazi.com/en/gpg-encrypt-backups-public-key/))
- `rclone check` after upload, so a "successful" backup is actually verified
- Retention by age, a lock file against overlapping runs, and a log file
- `--dry-run` mode

## Quick start

```bash
sudo mkdir -p /opt/rclone-offsite-backup && cd /opt/rclone-offsite-backup
# copy backup.sh and backup.conf.example here
sudo cp backup.conf.example backup.conf && sudo nano backup.conf
sudo chmod 700 backup.sh && sudo chmod 600 backup.conf

rclone config            # create the remote named in RCLONE_REMOTE
sudo ./backup.sh --dry-run
sudo ./backup.sh
```

Database credentials go in `/root/.my.cnf` (mode 600), not in the script:

```ini
[client]
user=backup
password=...
```

## Schedule it

```cron
# /etc/cron.d/rclone-backup — every night at 03:15
15 3 * * * root /opt/rclone-offsite-backup/backup.sh >/dev/null 2>&1
```

## Test your restores

A backup you have never restored is a hope, not a backup. Once a month, download one set and restore it to a test server:

```bash
rclone copy offsite:server-backups/$(hostname -s)/2026-01-01_0315 /tmp/restore-test
```

## License

MIT — use it, change it, no warranty. Questions or need help with your servers? [arootinshahbazi.com/en/services](https://arootinshahbazi.com/en/services/)
