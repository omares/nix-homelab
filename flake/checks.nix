{
  config,
  inputs,
  lib,
  ...
}:
let
  errors = import ./sops-vault-checks.nix {
    inherit lib;
    vault = inputs.nix-sops-vault.sops-vault;
    nodeNames = lib.attrNames config.mares.infrastructure.nodes;
    selectedItems = lib.mapAttrs (
      _: host: lib.unique host.config.sops-vault.items
    ) config.flake.nixosConfigurations;
  };
in
{
  flake = {
    checks = builtins.mapAttrs (
      system: deployLib:
      {
        sops-vault =
          assert lib.assertMsg (errors == [ ]) (lib.concatLines errors);
          inputs.nixpkgs.legacyPackages.${system}.runCommand "sops-vault" { } "touch $out";
      }
      // deployLib.deployChecks config.flake.deploy
    ) inputs.deploy-rs.lib;
  };
}
