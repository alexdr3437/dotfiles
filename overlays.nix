# Shared by the desktop and laptop configurations in flake.nix
{ inputs, nixpkgs-unstable }:
final: prev:
let
  unstable = nixpkgs-unstable.legacyPackages.${prev.stdenv.hostPlatform.system};
in
{
  zed-editor = unstable.zed-editor;

  # Actual Budget server (services.actual): unstable's recipe, built from the `custom` branch of
  # my fork (inputs.actual-src). When its yarn.lock changes:
  #   nix shell nixpkgs#yarn-berry_4.yarn-berry-fetcher -c \
  #     yarn-berry-fetcher missing-hashes ~/actual/yarn.lock > actual-missing-hashes.json
  # then rebuild, and paste the offlineCache hash the build fails with below.
  actual-server = unstable.actual-server.overrideAttrs (
    finalAttrs: old: {
      version = "26.12.0-custom";
      src = inputs.actual-src;
      srcs = [
        inputs.actual-src
        old.passthru.translations
      ];
      sourceRoot = "source/";
      missingHashes = ./actual-missing-hashes.json;
      offlineCache = unstable.yarn-berry_4.fetchYarnBerryDeps {
        inherit (finalAttrs) src missingHashes;
        hash = "sha256-97qsKL3YIPN5x1+ncNAjPjk46MbK6OC6SS6wF3k804M=";
      };
    }
  );
}
