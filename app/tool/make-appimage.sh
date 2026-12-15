#!/usr/bin/env bash
# Empacota o build Linux do PotePlay como AppImage.
# Uso: flutter build linux --release && tool/make-appimage.sh
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE="build/linux/x64/release/bundle"
if [ ! -x "$BUNDLE/poteplay" ]; then
  echo "Build Linux não encontrado. Rode: flutter build linux --release" >&2
  exit 1
fi

APPDIR="$(mktemp -d -p "$PWD/build")/PotePlay.AppDir"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" \
         "$APPDIR/usr/share/icons/hicolor/256x256/apps"
cp -r "$BUNDLE"/. "$APPDIR/usr/bin/"

# libmpv (player): o AppRun usa o libmpv DO SISTEMA quando existir
# (deps já estão lá). Embutimos só o libmpv + núcleo ffmpeg/mpv como
# reserva, fora as libs gigantes que qualquer desktop já tem
# (icu, flite, codec2, encoders x265/aom/svt/rav1e, lapack...).
# Isso derruba o AppImage de ~104 MB pra bem abaixo disso.
mkdir -p "$APPDIR/usr/bin/lib"
MPV_LIB="$(ldconfig -p | awk '/libmpv\.so\.2 / {print $NF; exit}')"
if [ -n "$MPV_LIB" ]; then
  { echo "$MPV_LIB"
    ldd "$MPV_LIB" 2>/dev/null | awk '/=> \// {print $3}'
  } | sort -u | while read -r lib; do
    case "$(basename "$lib")" in
      libc.so*|libm.so*|libdl.so*|libpthread.so*|librt.so*|ld-linux*|\
      libicudata.so*|libicuuc.so*|libicui18n.so*|libcodec2.so*|\
      libx265.so*|libaom.so*|libSvtAv1Enc.so*|librav1e.so*|\
      libflite*.so*|liblapack.so*|libgfortran.so*|libfftw3*.so*|\
      libslang.so*|librsvg*.so*|libjxl*.so*|libcrypto.so*|libssl.so*|\
      libstdc++.so*|libgcc_s.so*|libz.so*|liblzma.so*|libbz2.so*|\
      libpng*.so*|libjpeg*.so*|libfreetype.so*|libfontconfig.so*|\
      libharfbuzz.so*|libfribidi.so*|libglib*.so*|libgobject*.so*|\
      libgio*.so*|libgmodule*.so*|libdbus*.so*|libsystemd.so*|\
      libudev.so*|libX11*.so*|libxcb*.so*|libXext.so*|libXrandr.so*|\
      libXrender.so*|libXfixes.so*|libXi.so*|libXss.so*|libXv.so*|\
      libwayland*.so*|libxkbcommon*.so*|libGL*.so*|libEGL*.so*|\
      libdrm.so*|libgbm.so*|libasound.so*|libpulse*.so*|libjack*.so*|\
      libsndfile.so*|libsamplerate.so*|libspeex*.so*|libopus.so*|\
      libvorbis*.so*|libogg.so*|libFLAC.so*|libmp3lame.so*|\
      libtwolame.so*|libshine.so*|libsoxr.so*|libmysofa.so*|\
      libopenmpt.so*|libmodplug.so*|libgme.so*|libbs2b.so*|\
      libchromaprint.so*|libvidstab.so*|libzimg*.so*|libvmaf.so*|\
      libsrt*.so*|librist.so*|libzmq.so*|libgnutls.so*|libnettle.so*|\
      libhogweed.so*|libgmp.so*|libtasn1.so*|libp11-kit.so*|\
      libidn2.so*|libunistring.so*|libpsl.so*|libbrotli*.so*|\
      libexpat.so*|libuuid.so*|libffi.so*|libpcre*.so*|libselinux.so*|\
      libmount.so*|libblkid.so*|libcap.so*|libaudit.so*|libkmod.so*|\
      liblz4.so*|libzstd.so*|libsnappy.so*|libxml2.so*|libsqlite3.so*) ;;
      *) cp -nL "$lib" "$APPDIR/usr/bin/lib/" 2>/dev/null || true ;;
    esac
  done
  strip --strip-unneeded "$APPDIR"/usr/bin/lib/*.so* 2>/dev/null || true
fi

cat > "$APPDIR/poteplay.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=PotePlay
Comment=Catálogo de filmes, séries e anime com Simkl (Taverna do Pote)
Exec=poteplay
Icon=poteplay
Categories=AudioVideo;Video;
Terminal=false
EOF
cp "$APPDIR/poteplay.desktop" "$APPDIR/usr/share/applications/"

# Ícone provisório: usa o do launcher Android se existir.
ICON="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png"
if [ -f "$ICON" ]; then
  cp "$ICON" "$APPDIR/poteplay.png"
  cp "$ICON" "$APPDIR/usr/share/icons/hicolor/256x256/apps/poteplay.png"
fi

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
# libmpv do sistema primeiro (deps completas já instaladas);
# sem ele, usa o núcleo embutido no AppImage.
if ! ldconfig -p 2>/dev/null | grep -q 'libmpv\.so\.2'; then
  export LD_LIBRARY_PATH="$HERE/usr/bin/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
exec "$HERE/usr/bin/poteplay" "$@"
EOF
chmod +x "$APPDIR/AppRun"
chmod -R a+rX "$APPDIR"

# appimagetool: usa o do PATH ou baixa o oficial (AppImageKit) uma vez.
TOOL="$(command -v appimagetool || true)"
if [ -z "$TOOL" ]; then
  TOOL="$HOME/.cache/poteplay/appimagetool-x86_64.AppImage"
  if [ ! -x "$TOOL" ]; then
    mkdir -p "$(dirname "$TOOL")"
    curl -fsSL -o "$TOOL" \
      https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
    chmod +x "$TOOL"
  fi
fi

ARCH=x86_64 "$TOOL" --appimage-extract-and-run --comp zstd "$APPDIR" "PotePlay-x86_64.AppImage"
echo "Gerado: PotePlay-x86_64.AppImage"
