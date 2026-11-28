{
  description = "Ojuny wvkbd fork with working pointer and touch input";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAll (pkgs: {
        default = pkgs.wvkbd.overrideAttrs (old: {
          pname = "wvkbd-ojuny";
          version = "0.21-ojuny";
          src = self;
          patches = [ ];
        });
      });

      nixosModules.default = import ./nix/module.nix { inherit self; };
    };
}
