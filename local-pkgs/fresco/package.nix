{
  pkgs ? import <nixpkgs> {},
  lib,
  ...
}:
let
  version = "1.1.56";
in
pkgs.stdenv.mkDerivation {
  pname = "fresco";
  inherit version;

  # Arch `fresco-bin` package: a plain zstd tarball, simplest to extract.
  src = pkgs.fetchurl {
    url = "https://github.com/DibbayajyotiRoy/Fresco/releases/download/v${version}/fresco-bin-${version}-1-x86_64.pkg.tar.zst";
    sha256 = "sha256-lEj+RKb9Q2r/qOj74uduQWp5Zrh5iK+BPRUGCiA4jC0=";
  };

  # Rewrites the hardcoded /lib64/ld-linux-x86-64.so.2 interpreter and sets rpaths.
  nativeBuildInputs = with pkgs; [ zstd autoPatchelfHook ];

  buildInputs = with pkgs; [
    gtk4        # libgtk-4.so.1 (propagates pango/gdk-pixbuf/cairo/graphene/glib)
    libadwaita  # libadwaita-1.so.0
    mpv         # libmpv.so.2
    wayland     # libwayland-client.so.0
    libglvnd    # libEGL.so.1
    mesa        # libwayland-egl.so.1
  ];

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    tar --zstd -xf $src --strip-components=1 -C $out usr
    # Drop the ldconfig-probing launcher (Debian/Fedora-specific); make `fresco` the real binary.
    rm -f $out/bin/fresco
    ln -s fresco-bin $out/bin/fresco
    runHook postInstall
  '';

  meta = with lib; {
    description = "Live wallpapers for Linux - video, GIF, image and slideshow wallpapers";
    homepage = "https://github.com/DibbayajyotiRoy/Fresco";
    license = licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "fresco";
  };
}
