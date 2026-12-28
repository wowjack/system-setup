{
  description = "Declarative NixOS + Home Manager configuration for my machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Prebuilt, weekly-updated package/file index for comma and command-not-found.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative disk partitioning (hosts/<host>/disko.nix). `latest` follows releases.
    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Decrypts the sops-encrypted files in secrets/ on the machine (modules/nixos/secrets.nix).
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Declarative Flatpak apps from Flathub (modules/features/desktop/flatpak.nix).
    # No inputs of its own. `latest` follows releases.
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";
    # Claude code
    claude-code = {
      url = "github:sadjow/claude-code-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Google antigravity
    google-antigravity = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nix-index-database,
      disko,
      sops-nix,
      nix-flatpak,
      claude-code,
      google-antigravity,
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (nixpkgs) lib;

      # One directory per machine under hosts/, named like the machine's hostname
      # (nh picks the configuration by hostname). Every host runs the NixOS
      # release of the `nixpkgs` input. See ARCHITECTURE.md, "Hosts".
      hosts = [
        "jack-desktop-1"
        "jack-laptop-xps15"
      ];

      # A system with every module in modules/ (core, plus the features'
      # options) and the given host-specific modules.
      mkNixos =
        hostModules:
        lib.nixosSystem {
          modules = [
            home-manager.nixosModules.home-manager
            nix-index-database.nixosModules.nix-index
            disko.nixosModules.disko
            sops-nix.nixosModules.sops
            nix-flatpak.nixosModules.nix-flatpak
            {
              nixpkgs.overlays = [
                claude-code.overlays.default
                google-antigravity.overlays.default
              ];
            }
            ./modules
          ]
          ++ hostModules;
        };

      # The installer for a new machine (docs/installation.md).
      installer = import ./installer {
        inherit pkgs;
        inherit (disko.packages.${system}) disko;
      };

      mkHost =
        host: hardwareModule:
        mkNixos [
          ./hosts/${host}
          hardwareModule
        ];

      # A host's hardware configuration is generated on the machine by
      # nixos-generate-config (see docs/installation.md). Until it exists (and is `git add`ed:
      # flakes ignore untracked files) the host deliberately has no configuration,
      # so a system with made-up hardware can't be built.
      installedHosts = builtins.filter (
        host: builtins.pathExists ./hosts/${host}/hardware-configuration.nix
      ) hosts;
    in
    {
      nixosConfigurations = lib.genAttrs installedHosts (
        host: mkHost host ./hosts/${host}/hardware-configuration.nix
      );

      checks.${system} = import ./checks {
        inherit pkgs self installer;
        hmLib = home-manager.lib.hm;
        diskoLib = disko.lib;
        # The function the disko CLI evaluates (as the installer runs it).
        diskoCli = import "${disko}/cli.nix";
        sopsModule = sops-nix.nixosModules.sops;
        homeManagerModule = home-manager.nixosModules.home-manager;
        # Every host, installed or not, evaluated against stub hardware.
        systems = lib.genAttrs hosts (host: mkHost host ./checks/stub-hardware.nix);
        # Stand-in hosts with no optional feature and with every one (checks/feature-host.nix).
        featureSystems = import ./checks/feature-host.nix { inherit mkNixos; };
      };

      # `nix run .#install -- <host>` on a new machine's live ISO (see docs/installation.md).
      packages.${system}.install = installer;

      formatter.${system} = pkgs.nixfmt-tree;

      devShells.${system}.default = pkgs.mkShell {
        packages = with pkgs; [
          nixfmt
          nixfmt-tree
          statix
          deadnix
          nil
          ruff
          # Encrypting and editing secrets/ (docs/secrets.md).
          sops
          age
          mkpasswd
        ];
      };
    };
}
