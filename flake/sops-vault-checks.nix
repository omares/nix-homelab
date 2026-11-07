# Returns a list of error messages, empty when hosts and .sops.yaml agree.
{
  lib,
  vault,
  nodeNames,
  selectedItems,
}:
let
  extraAccess = lib.concatLists (
    lib.mapAttrsToList (
      host: items:
      let
        key = vault.hosts.${host} or null;
      in
      lib.optionals (key != null) (
        map
          (
            item:
            "${host} can decrypt secrets/${item}.yaml but no role selects it, remove its key from .sops.yaml and run: sops updatekeys secrets/${item}.yaml"
          )
          (
            lib.filter (item: lib.elem key vault.items.${item}.recipients && !(lib.elem item items)) (
              lib.attrNames vault.items
            )
          )
      )
    ) selectedItems
  );

  staleHosts = map (host: "host key '${host}' in .sops.yaml has no node in this repo") (
    lib.filter (host: !(lib.elem host nodeNames)) (lib.attrNames vault.hosts)
  );
in
extraAccess ++ staleHosts
