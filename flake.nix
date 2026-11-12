# Fork of urholaukkarinen/transform-gizmo (egui removed, bevy 0.20). The flake
# is only here to build/check/develop the fork the same way as my other
# libraries, upstream has no use for it.
{
  description = "mitchty's transform-gizmo fork";
  inputs = {
    flakelight.url = "github:nix-community/flakelight";
    flakelight-rust.url = "github:mitchty/flakelight-rust";
    nixpkgs.follows = "flakelight-rust/nixpkgs";
  };
  outputs =
    {
      self,
      flakelight,
      flakelight-rust,
      ...
    }:
    flakelight ./. (
      { lib, ... }:
      let
        # The bevy examples (and so clippy --all-targets) link the full bevy on
        # linux, same set nexus uses for its gui.
        linuxBevyNativeBuildInputs =
          { pkgs, lib, ... }:
          lib.optionals pkgs.stdenv.hostPlatform.isLinux [ pkgs.pkg-config ];

        linuxBevyBuildInputs =
          { pkgs, lib, ... }:
          lib.optionals pkgs.stdenv.hostPlatform.isLinux (
            with pkgs;
            [
              vulkan-loader
              wayland
              libxkbcommon
              libx11
              libxcursor
              libxi
              libxrandr
              alsa-lib
              udev
            ]
          );

        # So the examples find the wayland/x/vulkan libs when run from the devShell.
        linuxBevyEnv =
          {
            pkgs,
            lib,
            buildInputs,
            ...
          }:
          lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            LD_LIBRARY_PATH = lib.makeLibraryPath buildInputs;
          };
      in
      {
        imports = [ flakelight-rust.flakelightModules.default ];
        inputs.self = self;

        # The workspace root has no `[package]`, so name the checks here.
        pname = "transform-gizmo";

        systems = [
          "x86_64-linux"
          "aarch64-linux"
          "aarch64-darwin"
        ];

        nativeBuildInputs = linuxBevyNativeBuildInputs;
        buildInputs = linuxBevyBuildInputs;
        env = linuxBevyEnv;

        # flakelight-rust's devShell only carries the rust toolchain, not the
        # package inputs above, so plain `cargo run --example` needs them too.
        devShell =
          { pkgs, ... }:
          let
            inherit (pkgs) lib;
            injected = { inherit pkgs lib; };
            buildInputs = linuxBevyBuildInputs injected;
          in
          {
            packages = linuxBevyNativeBuildInputs injected ++ buildInputs;
            env = linuxBevyEnv (injected // { inherit buildInputs; });
          };

        # Includes the wgsl shader the bevy crate embeds, plus a loosey goose
        # deny.toml.
        fileset = lib.fileset.unions [
          (lib.fileset.fileFilter (f: f.hasExt "rs" || f.hasExt "wgsl" || f.name == "Cargo.toml") ./.)
          (./. + /Cargo.lock)
          ./deny.toml
        ];

        # Entry point for the `ci-check` job in .forgejo/workflows/ci.yaml.
        apps.ci =
          { pkgs, ... }:
          {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "ci";
                runtimeInputs = [ pkgs.nix ];
                text = ''
                  nix flake check -L
                '';
              }
            }/bin/ci";
          };
      }
    );
}
