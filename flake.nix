{

  inputs = {

    nixpkgs.url = "https://channels.nixos.org/nixos-26.11/nixexprs.tar.zst";
    nixpkgs-unstable.url = "https://channels.nixos.org/nixos-unstable-small/nixexprs.tar.zst";

    komapedia = {
      url = "github:Die-KoMa/mediawiki";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    akplanning = {
      url = "github:Die-KoMa/akplanning-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    aksync = {
      url = "github:Die-KoMa/aksync";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    kommemeorate = {
      url = "github:Die-KoMa/kommemeorate";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    wat = {
      url = "github:thelegy/wat";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    qed.url = "github:thelegy/qed/dev";
  };

  outputs =
    flakes@{
      wat,
      nixpkgs,
      ...
    }:
    let
      inherit (nixpkgs.lib) attrValues concatLists concatStringsSep;
      sopsPGPKeyDirs = [
        ./secrets/keys/users
        ./secrets/keys/hosts
      ];
      rekey =
        pkgs:
        pkgs.writeShellScriptBin "sops-rekey" ''
          ${pkgs.findutils}/bin/find . -type f -regextype posix-extended -regex '.*/secrets(/.*)?.ya?ml' -exec ${pkgs.sops}/bin/sops updatekeys {} \;
        '';
      withPkgs = wat.lib.withPkgsFor [ "x86_64-linux" ] nixpkgs [ flakes.sops-nix.overlays.default ];
    in
    wat.lib.mkWatRepo flakes (
      { findModules, findMachines, ... }:
      {
        loadModules = concatLists [
          [
            flakes.sops-nix.nixosModules.sops
            {
              nixpkgs.config = {
                # for mautrix-telegram, since KIF-KoMa 2025 needs
                # bridging to an encrypted channel
                permittedInsecurePackages = [ "olm-3.2.16" ];
              };
            }
          ]
          (attrValues flakes.kommemeorate.nixosModules)
          (attrValues flakes.komapedia.nixosModules)
          (attrValues flakes.akplanning.nixosModules)
          (attrValues flakes.aksync.nixosModules)
        ];
        loadOverlays = concatLists [
          [
            flakes.aksync.overlays.default
            flakes.kommemeorate.overlays.default
          ]
        ];
        outputs = {
          apps = withPkgs (
            pkgs:
            let
              sops-wrapper = pkgs.writeShellScript "sops-wrapper" ''
                export sopsPGPKeyDirs="${concatStringsSep " " sopsPGPKeyDirs}"
                source ${pkgs.sops-import-keys-hook}/nix-support/setup-hook
                sopsImportKeysHook
                exec ${pkgs.sops}/bin/sops "$@"
              '';
              dnscontrol-wrapper = pkgs.writeShellApplication {
                name = "dnscontrol-wrapper";

                runtimeInputs = pkgs.lib.attrValues {
                  inherit (pkgs)
                    dnscontrol
                    git
                    nodejs
                    sops
                    typescript
                    ;
                };

                text = ''
                  cd "$(git rev-parse --show-toplevel)"/dns

                  dnscontrol write-types
                  tsc --project tsconfig.json
                  exec sops exec-env creds.yaml "dnscontrol $*"
                '';
              };
            in
            {
              sops-rekey = {
                type = "app";
                program = "${rekey pkgs}/bin/sops-rekey";
              };
              sops = {
                type = "app";
                program = "${sops-wrapper}";
              };
              dnscontrol = {
                type = "app";
                program = "${pkgs.lib.getExe dnscontrol-wrapper}";
              };
            }
          );

          overlays.default = import ./pkgs flakes;

          nixosModules = findModules [ "KoMa" ] ./modules;

          nixosConfigurations = findMachines ./machines;

          formatter = withPkgs (pkgs: pkgs.treefmt);
        };
      }
    );
}
