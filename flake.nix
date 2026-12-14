{
  description = "ClearVideo: webcam enhancer for AMD Ryzen AI laptops (NPU + Radeon iGPU), as a virtual camera";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      # The NPU build is x86_64 (XDNA2) only.
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (nixpkgs) lib;

      version = (lib.importTOML ./engine/Cargo.toml).workspace.package.version;
      # Only what the build reads: editing bench/, npu/ or screenshots/ does not rebuild the package.
      src = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./engine/Cargo.toml
          ./engine/Cargo.lock
          ./engine/crates
          ./engine/setup
          ./tray
          ./LICENSE
          ./NOTICE
          ./README.md
        ];
      };

      clearvideoFor =
        pkgs:
        let
          clearvideo-npu = pkgs.callPackage ./nix/npu.nix { };
        in
        pkgs.callPackage ./nix/package.nix { inherit clearvideo-npu src version; };
    in
    {
      packages.${system} = rec {
        clearvideo = clearvideoFor pkgs;
        clearvideo-npu = clearvideo.npu;
        default = clearvideo;
      };

      overlays.default = final: _prev: { clearvideo = clearvideoFor final; };

      nixosModules.default = import ./nix/module.nix self;
      nixosModules.clearvideo = self.nixosModules.default;

      devShells.${system}.default = pkgs.mkShell {
        inputsFrom = [ self.packages.${system}.clearvideo ];
        packages = with pkgs; [
          cargo
          rustc
          clippy
          rustfmt
          rust-analyzer
          (python3.withPackages (ps: [
            ps.pygobject3
            ps.pillow
            ps.pytest
          ]))
        ];
        LD_LIBRARY_PATH = lib.makeLibraryPath [ pkgs.vulkan-loader ];
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
