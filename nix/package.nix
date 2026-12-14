# ClearVideo: the engine, its user unit, the reactions atlas, the tray and the prebuilt NPU build; the Nix counterpart
# of engine/setup/arch/PKGBUILD. The capability and the virtual camera (clearvideo-setup-camera on Arch) are NixOS
# configuration, not files: see nix/module.nix.
{
  lib,
  rustPlatform,
  clearvideo-npu,
  shaderc,
  libva,
  vulkan-loader,
  patchelf,
  python3,
  fontconfig,
  makeFontsConf,
  makeWrapper,
  noto-fonts-color-emoji,
  gobject-introspection,
  wrapGAppsHook3,
  gtk3,
  gdk-pixbuf,
  libayatana-appindicator,
  libheif,
  libjxl,
  librsvg,
  coreutils,
  systemd,
  src,
  version,
}:

let
  # The tray's python: GTK through PyGObject, Pillow for the background pictures (tray/cvbg.py).
  pythonEnv = python3.withPackages (ps: [
    ps.pygobject3
    ps.pillow
  ]);
  # Build-time only: engine/setup/emoji_atlas.py finds the font with fc-match.
  atlasPython = python3.withPackages (ps: [ ps.pillow ]);
in
rustPlatform.buildRustPackage {
  pname = "clearvideo";
  inherit version src;

  cargoRoot = "engine";
  buildAndTestSubdir = "engine";
  cargoLock.lockFile = ../engine/Cargo.lock;
  cargoBuildFlags = [
    "-p"
    "clearvideo"
  ];

  nativeBuildInputs = [
    shaderc # glslc, run by the build.rs of cv-gpu, cv-pre and cv-post
    patchelf
    makeWrapper
    fontconfig
    gobject-introspection
    wrapGAppsHook3
  ];
  buildInputs = [
    libva # linked: VA-API JPEG decode
    gtk3
    gdk-pixbuf
    libayatana-appindicator
    pythonEnv
  ];

  # The engine's tests need the GPU, the NPU and the golden fixtures in ~/.cache/clearvideo.
  doCheck = false;

  postPatch = ''
    substituteInPlace engine/crates/cv-npu/src/npu.rs \
      --replace-fail '"/usr/lib/clearvideo/npu"' "\"${clearvideo-npu}/lib/clearvideo/npu\""
    substituteInPlace engine/crates/cv-post/src/reactions.rs \
      --replace-fail '"/usr/share/clearvideo/reactions.atlas"' "\"$out/share/clearvideo/reactions.atlas\"" \
      --replace-fail '/usr/share/clearvideo,' "$out/share/clearvideo,"
    substituteInPlace engine/setup/clearvideo.service \
      --replace-fail 'ExecStart=/usr/bin/clearvideo' "ExecStart=$out/bin/clearvideo" \
      --replace-fail '/bin/kill' '${coreutils}/bin/kill'
    substituteInPlace tray/clearvideo-tray.py \
      --replace-fail 'Path("/usr/lib/clearvideo")' "Path(\"$out/lib/clearvideo\")"
    substituteInPlace tray/clearvideo-tray.py tray/cvbg.py \
      --replace-fail '#!/usr/bin/python3' '#!${pythonEnv.interpreter}'
  '';

  postBuild = ''
    XDG_CACHE_HOME=$TMPDIR FONTCONFIG_FILE=${
      makeFontsConf { fontDirectories = [ noto-fonts-color-emoji ]; }
    } \
      ${atlasPython.interpreter} engine/setup/emoji_atlas.py reactions.atlas
  '';

  # Only the tray is a GTK app: the engine must stay a plain ELF so that a capability wrapper can exec it.
  dontWrapGApps = true;

  postInstall = ''
    install -Dm644 reactions.atlas $out/share/clearvideo/reactions.atlas
    install -Dm644 engine/setup/clearvideo.service $out/lib/systemd/user/clearvideo.service

    install -Dm755 tray/clearvideo-tray.py $out/bin/clearvideo-tray
    install -Dm644 tray/cvbg.py $out/lib/clearvideo/cvbg.py
    install -Dm644 tray/clearvideo-tray.desktop $out/share/applications/clearvideo-tray.desktop

    install -Dm644 -t $out/share/licenses/clearvideo LICENSE NOTICE
    ln -s ${clearvideo-npu}/share/licenses/clearvideo $out/share/licenses/clearvideo/npu
    install -Dm644 README.md $out/share/doc/clearvideo/README.md
  '';

  postFixup = ''
    # ash dlopens libvulkan.so.1: a RUNPATH (unlike LD_LIBRARY_PATH) still applies under a capability wrapper's
    # secure execution. The ICDs come from /run/opengl-driver (hardware.graphics).
    patchelf --add-rpath ${lib.makeLibraryPath [ vulkan-loader ]} $out/bin/clearvideo

    wrapProgram $out/bin/clearvideo-tray \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : ${
        lib.makeBinPath [
          systemd # systemctl --user
          libheif # heif-dec, heif-info
          libjxl # djxl, jxlinfo
          librsvg # rsvg-convert
        ]
      }
  '';

  passthru.npu = clearvideo-npu;

  meta = {
    description = "Webcam enhancer for AMD Ryzen AI laptops: face lighting, denoising, background blur; a virtual camera";
    homepage = "https://github.com/LLJY/clearvideo";
    license = with lib.licenses; [
      gpl3Plus
      asl20
      mit
      ofl
    ];
    mainProgram = "clearvideo";
    platforms = [ "x86_64-linux" ];
  };
}
