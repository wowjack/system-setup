{
  description = "Declarative NixOS + Home Manager configuration for my machines";

  inputs = {
    # One nixpkgs + Home Manager pair per NixOS release in use (see `releases`
    # below). 26.05 is also the one used for the dev shell, formatter and checks.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs-26-11.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager-26-11 = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs-26-11";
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
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      nixpkgs-26-11,
      home-manager-26-11,
      nix-index-database,
      disko,
      sops-nix,
      nix-flatpak,
      claude-code,
    }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (nixpkgs) lib;

      # The NixOS releases hosts can run, each a nixpkgs with its matching Home Manager.
      releases = {
        "26.05" = { inherit nixpkgs home-manager; };
        "26.11" = {
          nixpkgs = nixpkgs-26-11;
          home-manager = home-manager-26-11;
        };
      };

      # One directory per machine under hosts/, named like the machine's hostname
      # (nh picks the configuration by hostname), and the NixOS release it runs.
      # See ARCHITECTURE.md, "Hosts".
      hosts = {
        jack-desktop-1 = "26.05";
        jack-laptop-xps15 = "26.11";
      };

      # A system on `release`: every module in modules/ (core, plus the features'
      # options) and the given host-specific modules.
      mkNixos =
        release: hostModules:
        releases.${release}.nixpkgs.lib.nixosSystem {
          modules = [
            releases.${release}.home-manager.nixosModules.home-manager
            nix-index-database.nixosModules.nix-index
            disko.nixosModules.disko
            sops-nix.nixosModules.sops
            nix-flatpak.nixosModules.nix-flatpak
            { nixpkgs.overlays = [ claude-code.overlays.default ]; }
            ./modules
          ]
          ++ hostModules;
        };

      # The installer for a new machine (README.md, "Installing on a new machine").
      installer = import ./installer {
        inherit pkgs;
        inherit (disko.packages.${system}) disko;
      };

      mkHost =
        host: hardwareModule:
        mkNixos hosts.${host} [
          ./hosts/${host}
          hardwareModule
        ];

      # A host's hardware configuration is generated on the machine by
      # nixos-generate-config (see README.md). Until it exists (and is `git add`ed:
      # flakes ignore untracked files) the host deliberately has no configuration,
      # so a system with made-up hardware can't be built.
      installedHosts = builtins.filter (
        host: builtins.pathExists ./hosts/${host}/hardware-configuration.nix
      ) (builtins.attrNames hosts);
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
        systems = lib.mapAttrs (host: _: mkHost host ./checks/stub-hardware.nix) hosts;
        # Stand-in hosts with no optional feature and with every one (checks/feature-host.nix).
        featureSystems = import ./checks/feature-host.nix { inherit mkNixos; };
      };

      # `nix run .#install -- <host>` on a new machine's live ISO (see README.md).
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
          # Encrypting and editing secrets/ (README.md, "Secrets").
          sops
          age
          mkpasswd
        ];
      };
    };
}
