{ inputs, lib, ... }:
let
  inherit (inputs.nix-sops-vault.sops-vault) items;

  # "item secret" per line, read by the report script.
  secretList = lib.concatStringsSep "\n" (
    lib.concatLists (lib.mapAttrsToList (item: v: map (secret: "${item} ${secret}") v.secrets) items)
  );
in
{
  perSystem =
    { pkgs, ... }:
    {
      apps.sops-unused = {
        type = "app";
        meta.description = "List vault secrets whose name appears nowhere in roles/, modules/ or flake/";
        program = lib.getExe (
          pkgs.writeShellApplication {
            name = "sops-unused";
            runtimeInputs = [ pkgs.ripgrep ];
            text = ''
              if [[ ! -d roles || ! -d modules ]]; then
                echo "sops-unused: run from the nix-proxmox repo root" >&2
                exit 1
              fi

              echo "Not found by name (may still be built dynamically or used outside Nix):"
              while read -r item secret; do
                rg -q -F --glob '*.nix' -- "$secret" roles modules flake || echo "  secrets/$item.yaml: $secret"
              done <<'EOF_SECRETS'
              ${secretList}
              EOF_SECRETS
            '';
          }
        );
      };
    };
}
