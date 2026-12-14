# The prebuilt NPU build a release publishes (the PKGBUILD's _npu/_npu_tag): compiling it takes the IRON toolchain,
# which is not packaged. Installed byte for byte except for the ELF interpreter/RUNPATH of its shared objects, which
# the shim does not hash (it hashes the xclbin, instruction streams and weights only).
{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  zstd,
  stdenv,
  libuuid,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "clearvideo-npu";
  version = "87bd4f96d5d7c7fc";
  tag = "v1.1.0";

  src = fetchurl {
    url = "https://github.com/LLJY/clearvideo/releases/download/${finalAttrs.tag}/clearvideo-npu-${finalAttrs.version}.tar.zst";
    hash = "sha256-SyyQUqDMHOmZXbdGeBNsGSHpMt72WPZl/0LYktcyPUc=";
  };

  nativeBuildInputs = [
    autoPatchelfHook
    zstd
  ];
  buildInputs = [
    stdenv.cc.cc.lib # libstdc++, libgcc_s
    (lib.getLib libuuid) # XRT
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/lib/clearvideo $out/share/licenses/clearvideo
    cp -a npu $out/lib/clearvideo/npu
    cp -a licenses/. $out/share/licenses/clearvideo/
    runHook postInstall
  '';

  meta = {
    description = "Prebuilt ClearVideo NPU design (XDNA2) with its copy of XRT";
    homepage = "https://github.com/LLJY/clearvideo";
    license = with lib.licenses; [
      asl20
      mit
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
})
