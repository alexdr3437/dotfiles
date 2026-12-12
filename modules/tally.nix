{ inputs, pkgs, ... }:
let
  package = inputs.tally.packages.${pkgs.stdenv.hostPlatform.system}.default;
  dataDir = "/var/lib/tally";
in
{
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

  # Served at https://tally.home by home-dns.nix, backed up by tally-backup.nix. Actual is still the
  # budget of record
  systemd.services.tally = {
    description = "tally, the personal finance app";
    wantedBy = [ "multi-user.target" ];
    after = [ "network.target" ];

    environment = {
      TALLY_DB = "${dataDir}/tally.db";
      TALLY_LISTEN = "127.0.0.1:5007";
      # tally 0.5.4+ answers only to loopback, the listen address and these names (421 otherwise)
      TALLY_ALLOWED_HOSTS = "tally.home";
    };

    serviceConfig = {
      ExecStart = "${package}/bin/tally serve";
      User = "tally";
      Group = "tally";
      StateDirectory = "tally";
      StateDirectoryMode = "0700";
      Restart = "on-failure";
      # the model provider settings receipt-ingest uses (RECEIPT_API_KEY, RECEIPT_BASE_URL),
      # for grouping payees; PAYEE_MODEL picks the model. Payee names and bank text go to it
      EnvironmentFile = "/etc/receipt-ingest/env";

      NoNewPrivileges = true;
      PrivateTmp = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      ReadWritePaths = [ dataDir ];
    };
  };
}
