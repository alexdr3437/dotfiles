{
  config,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/virtualisation/linode-config.nix")
  ];

  networking.hostName = "linode";

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  time.timeZone = "America/Toronto";

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
  };

  # Add the public key used to administer the VPS before deploying the image.
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL8t/syQrxBwqGDeciO+4KAycDGllBAjAgMliSYR4ofW alex@nixos-desktop"
  ];

  users.groups.restic = { };
  users.users.restic = {
    isSystemUser = true;
    group = "restic";
    home = "/srv/restic";
    createHome = true;
    shell = pkgs.bashInteractive;

    openssh.authorizedKeys.keys = [
      ''restrict,command="internal-sftp" ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL8t/syQrxBwqGDeciO+4KAycDGllBAjAgMliSYR4ofW alex@nixos-desktop''
    ];
  };

  systemd.tmpfiles.rules = [
    "d /srv/restic/actual 0700 restic restic -"
    "d /srv/restic/tally 0700 restic restic -"
  ];

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      22
      80
      443
    ];
  };

  services.tailscale.enable = true;

  networking.firewall = {
    trustedInterfaces = [ "tailscale0" ];
    allowedUDPPorts = [ config.services.tailscale.port ];
  };

  environment.systemPackages = with pkgs; [
    btop
    ripgrep
    neovim
    ghostty.terminfo
  ];

  system.stateVersion = "26.05";
}
