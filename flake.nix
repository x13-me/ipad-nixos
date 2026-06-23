{
  description = "iPad NixOS - Linux on iPad via checkm8/pongoOS";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    devenv = {
      url = "github:cachix/devenv";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, devenv, ... }@inputs:
    let
      # Define systems this flake supports building on
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];

      # Helper to generate outputs for each supported system
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;

      # Function to get packages for a specific system
      getPkgsForSystem = system: import nixpkgs {
        inherit system;
        config = { allowUnfree = true; }; # Allow unfree packages if needed
      };

      # Function to get cross-compilation packages for a system targeting aarch64 (glibc)
      getCrossPkgsForSystem = system: import nixpkgs {
        localSystem.system = system;
        crossSystem.system = "aarch64-linux";
        config = { allowUnfree = true; };
      };

      # Function to get musl cross-compilation packages for a system targeting aarch64-musl
      getMuslCrossPkgsForSystem = system: import nixpkgs {
        localSystem.system = system;
        crossSystem = {
          config = "aarch64-unknown-linux-musl";
        };
        config = { allowUnfree = true; };
      };
    in
    {
      devShells = forAllSystems (system: {
        default = devenv.lib.mkShell {
          inherit inputs;
          pkgs = getPkgsForSystem system;
          modules = [ ./devenv.nix ];
        };
      });

      packages = forAllSystems (system:
        let
          pkgs = getPkgsForSystem system;
          # Determine if we are doing native aarch64 build or cross-compilation
          isNativeAarch64 = system == "aarch64-linux";
          pkgsForKernel = if isNativeAarch64 then pkgs else getCrossPkgsForSystem system;
          pkgsForInitramfs = getMuslCrossPkgsForSystem system; # Always use musl cross for initramfs
        in
        {
          # Linux kernel for iPad Air 2 (A8X)
          kernel = pkgsForKernel.callPackage ./kernel {};

          # Minimal initramfs — entire root filesystem in RAM
          initramfs = pkgsForInitramfs.callPackage ./nixos/initramfs.nix {};
        }
      );
    };
}