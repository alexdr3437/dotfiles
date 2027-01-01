{ lib, pkgs, ... }:
let
  dataDir = "/var/lib/tally";
  # Consistent copies of the databases, taken while tally keeps running
  snapshotDir = "/var/backup/tally";
  sqlite = "${pkgs.sqlite}/bin/sqlite3";
  # How many bytes all the backups take on the server, for tally's Settings page. Only this job has
  # the repository's password, so it leaves the number where tally can read it
  storedFile = "/var/lib/tally-backup/stored-bytes";
  writeStored = pkgs.writeShellScript "tally-backup-stored" ''
    set -euo pipefail
    ${pkgs.restic}/bin/restic stats --mode raw-data --json \
      | ${pkgs.jq}/bin/jq -e .total_size > ${storedFile}.new
    mv ${storedFile}.new ${storedFile}
  '';
in
{
  programs.ssh.extraConfig = ''
    Host actual-backup-linode
      HostName linode
      User restic
      IdentityFile /home/alex/.ssh/id_ed25519
      IdentitiesOnly yes
      UserKnownHostsFile /home/alex/.ssh/known_hosts
  '';

  # Before the first run, as root on this host:
  #   install -m 0600 /dev/null /etc/restic/tally-password && $EDITOR /etc/restic/tally-password
  services.restic.backups.tally = {
    initialize = true;
    repository = "sftp:actual-backup-linode:/srv/restic/tally";
    passwordFile = "/etc/restic/tally-password";

    # The snapshots, and the receipt PDFs beside the live databases (receipts/<hash>.pdf
    # never change once written, so copying them live is safe). The live databases and
    # their WAL files are left out: copying them mid-write can give a broken copy.
    paths = [
      snapshotDir
      dataDir
    ];
    exclude = [
      "${dataDir}/tally.db"
      "${dataDir}/tally.db-wal"
      "${dataDir}/tally.db-shm"
      "${dataDir}/health.db"
      "${dataDir}/health.db-wal"
      "${dataDir}/health.db-shm"
    ];

    # SQLite's online backup, then a check that the copy reads back whole. health.db is the copy of
    # Apple Health (tally 0.20.0+), which tally makes when it is first needed
    backupPrepareCommand = ''
      set -eu
      install -d -m 0700 ${snapshotDir}
      for db in tally health; do
        rm -f ${snapshotDir}/$db.db
        if [ "$db" = health ] && [ ! -e ${dataDir}/health.db ]; then
          continue
        fi
        ${sqlite} ${dataDir}/$db.db ".backup '${snapshotDir}/$db.db'"
        result=$(${sqlite} ${snapshotDir}/$db.db "PRAGMA integrity_check")
        if [ "$result" != "ok" ]; then
          echo "tally backup: the snapshot of $db.db failed its integrity check: $result" >&2
          exit 1
        fi
      done
    '';
    backupCleanupCommand = "rm -f ${snapshotDir}/tally.db ${snapshotDir}/health.db";

    extraBackupArgs = [ "--tag tally" ];

    pruneOpts = [
      "--keep-daily 7"
      "--keep-weekly 5"
      "--keep-monthly 12"
    ];
    runCheck = true;
    checkOpts = [ "--read-data-subset=5%" ];

    timerConfig = {
      OnCalendar = "04:00";
      Persistent = true;
      RandomizedDelaySec = "30m";
    };
  };

  systemd.services.restic-backups-tally.serviceConfig = {
    StateDirectory = "tally-backup";
    # Last, once the backup, prune and check are done. "-": failing here doesn't fail the backup
    ExecStart = lib.mkAfter [ "-${writeStored}" ];
  };
  systemd.services.tally.environment.TALLY_BACKUP_STORED_FILE = storedFile;
}
