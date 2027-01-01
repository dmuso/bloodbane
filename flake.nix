{
  description = "Bloodbane declarative view framework workspace (Blood 0.0.29 + Bloody/OrcBlood/Bloodshot demos)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    bloody = {
      url = "github:devteapot/bloody/5276a14e734b9f376348e4e9bfa5696304ebf960";
      flake = false;
    };
    orcblood = {
      url = "github:TheOrcDev/orc-blood/31b3d3d1866ac0017a0aaee17a5536e9d16163b8";
      flake = false;
    };
    bloodshot = {
      url = "github:anomalyco/bloodshot/bf05ce1d2d63a27b1e9570b5a6318e2edc26ff66";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, bloody, orcblood, bloodshot }:
    let
      systems = [ "aarch64-darwin" "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system:
        f (import nixpkgs { inherit system; }));
      bloodVersion = "0.0.29";
      wgpuVersion = "v29.0.1.1";

      bloodAsset = pkgs:
        if pkgs.stdenv.hostPlatform.isDarwin && pkgs.stdenv.hostPlatform.isAarch64 then {
          url = "https://github.com/anomalyco/blood/releases/download/v${bloodVersion}/blood-${bloodVersion}-macos-arm64.tar.gz";
          hash = "sha256-+dCMZiMuzyCsm1dlPpVW/R8h6VbnLK4rp8+CnjA+foY=";
        } else if pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.hostPlatform.isx86_64 then {
          url = "https://github.com/anomalyco/blood/releases/download/v${bloodVersion}/blood-${bloodVersion}-linux-x86_64.tar.gz";
          hash = "sha256-m3lTfWCWdHl56h1j2SoUqs1KBBq44bTG6OdDKatCEIM=";
        } else if pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.hostPlatform.isAarch64 then {
          url = "https://github.com/anomalyco/blood/releases/download/v${bloodVersion}/blood-${bloodVersion}-linux-arm64.tar.gz";
          hash = "sha256-fYnDc7kyrjGMAiZE5xAfqaLNeS/yk+dgEsGavMW1ECU=";
        } else
          throw "Blood ${bloodVersion} is not packaged for ${pkgs.stdenv.hostPlatform.system}";

      wgpuAsset = pkgs:
        if pkgs.stdenv.hostPlatform.isDarwin && pkgs.stdenv.hostPlatform.isAarch64 then {
          url = "https://github.com/gfx-rs/wgpu-native/releases/download/${wgpuVersion}/wgpu-macos-aarch64-release.zip";
          hash = "sha256-pXl6N7Gt9yC81dz/spHtu9W3sUvgo4dMKOY5OmVaej4=";
        } else if pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.hostPlatform.isx86_64 then {
          url = "https://github.com/gfx-rs/wgpu-native/releases/download/${wgpuVersion}/wgpu-linux-x86_64-release.zip";
          hash = "sha256-laTZDAcQBamNA+qzSL6qawfhbrANHc25+DSPdeuX7Fo=";
        } else if pkgs.stdenv.hostPlatform.isLinux && pkgs.stdenv.hostPlatform.isAarch64 then {
          url = "https://github.com/gfx-rs/wgpu-native/releases/download/${wgpuVersion}/wgpu-linux-aarch64-release.zip";
          hash = "sha256-AV/N8duuguYUp4PMOAF+U5muCSeoif6bacm2ZLxhtHo=";
        } else
          throw "wgpu-native ${wgpuVersion} is not packaged for ${pkgs.stdenv.hostPlatform.system}";

      bloodPackage = pkgs:
        let asset = bloodAsset pkgs;
        in pkgs.stdenvNoCC.mkDerivation {
          pname = "blood";
          version = bloodVersion;
          src = pkgs.fetchurl { inherit (asset) url hash; };
          sourceRoot = ".";
          installPhase = ''
            runHook preInstall
            mkdir -p $out/bin $out/share/blood
            cp blood blood-dev $out/bin/
            cp -R std-store $out/bin/std-store
            cp -R share/. $out/share/blood/
            runHook postInstall
          '';
        };

      wgpuNativePackage = pkgs:
        let asset = wgpuAsset pkgs;
        in pkgs.stdenvNoCC.mkDerivation {
          pname = "wgpu-native";
          version = wgpuVersion;
          src = pkgs.fetchurl { inherit (asset) url hash; };
          dontUnpack = true;
          nativeBuildInputs = [ pkgs.unzip ];
          installPhase = ''
            runHook preInstall
            mkdir -p $out/include $out/lib
            unzip -q $src -d unpack
            cp -R unpack/include/. $out/include/
            cp unpack/lib/libwgpu_native.a $out/lib/libwgpu_native.a
            runHook postInstall
          '';
        };
    in {
      packages = forAllSystems (pkgs: rec {
        blood = bloodPackage pkgs;
        wgpu-native = wgpuNativePackage pkgs;
      });

      devShells = forAllSystems (pkgs:
        let
          blood = bloodPackage pkgs;
          wgpuNative = wgpuNativePackage pkgs;
          libpng = pkgs.libpng;
          isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
          # Blood rejects Nix store paths in package.blood C flags, so inject the
          # Nix-provided libpng include/lib directories through the compiler wrapper.
          bloodClang = pkgs.writeShellScriptBin "clang" ''
            exec ${if isDarwin then "/usr/bin/clang" else "${pkgs.clang}/bin/clang"} \
              -I${libpng.dev}/include -L${libpng.out}/lib "$@"
          '';
          commonPackages = [
            blood
            wgpuNative
            libpng
            pkgs.python3
            pkgs.ripgrep
            pkgs.coreutils
            pkgs.git
            pkgs.ffmpeg
            pkgs.gnutar
            pkgs.gzip
            pkgs.curl
          ];
          linuxGraphics = pkgs.lib.optionals (!isDarwin) [
            pkgs.clang
            pkgs.lld
            pkgs.vulkan-loader
            pkgs.wayland
            pkgs.libxkbcommon
            pkgs.libx11
            pkgs.xorg.libXcursor
            pkgs.xorg.libXi
            pkgs.xorg.libXrandr
            pkgs.alsa-lib
          ];
          commonEnv = ''
            export BLOOD_CC=${bloodClang}/bin/clang
            export BLOODY_SRC=${bloody}
            export BLOODY_WGPU=${wgpuNative}
            export ORC_BLOOD_SRC=${orcblood}
            export BLOODSHOT_SRC=${bloodshot}
          '';
          bloodyShell = pkgs.mkShell {
            packages = commonPackages ++ linuxGraphics;
            shellHook = commonEnv + ''
              ./scripts/setup-bloody.sh
            '';
          };
          orcShell = pkgs.mkShell {
            packages = commonPackages ++ [
              pkgs.nodejs_22
            ] ++ linuxGraphics;
            shellHook = commonEnv + ''
              export PATH="$PWD/node_modules/.bin:$PATH"
            '';
          };
          bloodshotShell = pkgs.mkShell {
            packages = commonPackages ++ linuxGraphics;
            shellHook = commonEnv + ''
              export BLOODSHOT_SRC=${bloodshot}
            '';
          };
        in {
          default = bloodyShell;
          bloody = bloodyShell;
          client = bloodyShell;
          orc = orcShell;
          bloodshot = bloodshotShell;
        });
    };
}
