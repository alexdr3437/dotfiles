# Shared by the desktop and laptop configurations in flake.nix
{ inputs, nixpkgs-unstable }:
final: prev:
let
  unstable = nixpkgs-unstable.legacyPackages.${prev.stdenv.hostPlatform.system};
in
{
  zed-editor = unstable.zed-editor;
}
