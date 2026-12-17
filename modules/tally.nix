{ inputs, pkgs, ... }:
let
  package = inputs.tally.packages.${pkgs.stdenv.hostPlatform.system}.default;
  dataDir = "/var/lib/tally";
  # Syncthing (modules/syncthing.nix) puts new scans here; tally takes in every .pdf, in any letter
  # case, once it has stopped changing, except names starting with a dot
  inbox = "/srv/receipts";
  # each scan tally has read moves here, as 2026_11_15_fortinos_12800.pdf; not synced to the phone
  processed = "/srv/receipts-processed";
in
{
  # Emailed receipts: every 2 hours, or on "Check Gmail" in tally, Gmail messages labelled Receipts are
  # saved to the inbox as PDFs. It needs /etc/receipt-mail/gmail (nix/README.md in tally's repository).
  # The module comes from tally, imported in flake.nix
  services.receipt-mail = {
    enable = true;
    folder = inbox;
  };

  # The CLI. sudo drops TALLY_DB, so name the database:
  #   sudo -u tally tally --db /var/lib/tally/tally.db import-actual <export.zip>
  environment.systemPackages = [ package ];
  environment.variables.TALLY_DB = "${dataDir}/tally.db";

  users.users.tally = {
    isSystemUser = true;
    group = "tally";
    home = dataDir;
  };
  users.groups.tally = { };

  # alex (Syncthing) and the tally group share both: setgid, so each new file takes the group. tally
  # needs write on the inbox only to delete a scan it has moved, and its copies are 0644, which the
  # 2770 folder keeps from anyone but alex and tally
  systemd.tmpfiles.rules = [
    "d ${inbox} 2770 alex tally -"
    "d ${processed} 2770 alex tally -"
  ];

  # Served at https://tally.home by home-dns.nix, backed up by tally-backup.nix. It replaced Actual,
  # whose data stays in /var/lib/private/actual
  systemd.services.tally = {
    description = "tally, the personal finance app";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];

    # tally 0.13.14+ reads receipts with the Claude CLI first (claude -p, unfree: allowUnfree is set
    # in hosts/desktop), on the subscription token CLAUDE_CODE_OAUTH_TOKEN from the EnvironmentFile,
    # with ${dataDir}/claude as its home; without the token it falls back to RECEIPT_MODEL
    path = [ pkgs.claude-code ];

    environment = {
      TALLY_DB = "${dataDir}/tally.db";
      TALLY_LISTEN = "127.0.0.1:5007";
      # tally 0.5.4+ answers only to loopback, the listen address and these names (421 otherwise)
      TALLY_ALLOWED_HOSTS = "tally.home";
      # the receipt watcher; it needs RECEIPT_API_KEY from the EnvironmentFile
      TALLY_RECEIPT_INBOX = inbox;
      TALLY_RECEIPT_PROCESSED = processed;
    };

    serviceConfig = {
      ExecStart = "${package}/bin/tally serve";
      User = "tally";
      Group = "tally";
      StateDirectory = "tally";
      StateDirectoryMode = "0700";
      Restart = "on-failure";
      # the model provider settings (RECEIPT_API_KEY, RECEIPT_BASE_URL), kept from receipt-ingest, for
      # reading receipts and grouping payees; PAYEE_MODEL picks the payee model. Scans, payee names
      # and bank text go to it
      EnvironmentFile = "/etc/receipt-ingest/env";

      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = [
        dataDir
        inbox
        processed
      ];
    };
  };
}
