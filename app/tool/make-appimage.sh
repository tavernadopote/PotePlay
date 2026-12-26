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
         "$APPDIR/usr/share/icons/hicolor/512x512/apps"
cp -r "$BUNDLE"/. "$APPDIR/usr/bin/"

# libmpv (player): embutimos o libmpv + o fechamento COMPLETO de
# dependências dele (ffmpeg e todos os codecs: codec2, x265, aom,
# svt-av1, rav1e, flite, jxl, icu...). Excluir codec daqui quebra o
# carregamento do libavcodec em PC que não tem essas libs, e o
# player fica sem codec nenhum. Só ficam de fora a base do sistema
# (glibc) e a pilha gráfica/áudio, que precisa ser a do PC do
# usuário (GL/EGL/Wayland/X11/ALSA/Pulse). O AppRun prefere SEMPRE
# o embutido: libmpv do sistema pode vir sem codecs.
mkdir -p "$APPDIR/usr/bin/lib"
MPV_LIB="$(ldconfig -p | awk '/libmpv\.so\.2 / {print $NF; exit}')"
if [ -n "$MPV_LIB" ]; then
  { echo "$MPV_LIB"
    ldd "$MPV_LIB" 2>/dev/null | awk '/=> \// {print $3}'
  } | sort -u | while read -r lib; do
    case "$(basename "$lib")" in
      libc.so*|libm.so*|libdl.so*|libpthread.so*|librt.so*|ld-linux*|\
      libGL*.so*|libEGL*.so*|libdrm.so*|libgbm.so*|\
      libwayland*.so*|libxkbcommon*.so*|libX11*.so*|libxcb*.so*|\
      libXext.so*|libXrandr.so*|libXrender.so*|libXfixes.so*|\
      libXi.so*|libXss.so*|libXv.so*|libasound.so*|libpulse*.so*|\
      libjack*.so*|libsystemd.so*|libudev.so*|libdbus*.so*) ;;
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
Exec=poteplay %u
Icon=poteplay
MimeType=x-scheme-handler/stremio;
Categories=AudioVideo;Video;
Terminal=false
EOF
cp "$APPDIR/poteplay.desktop" "$APPDIR/usr/share/applications/"

# Ícone oficial versionado no repo (512x512). O launcher Android é
# binário fora do snapshot do GitHub: usá-lo aqui fazia o AppImage da
# CI nascer sem ícone em silêncio (Gear Lever mostrava o genérico).
# Sem ícone é erro de empacotamento, nunca AppImage pela metade.
ICON="assets/icon.png"
if [ ! -f "$ICON" ]; then
  echo "Ícone do AppImage não encontrado: $ICON" >&2
  exit 1
fi
cp "$ICON" "$APPDIR/poteplay.png"
ln -s poteplay.png "$APPDIR/.DirIcon"
cp "$ICON" "$APPDIR/usr/share/icons/hicolor/512x512/apps/poteplay.png"
for f in "$APPDIR/poteplay.desktop" \
         "$APPDIR/usr/share/applications/poteplay.desktop" \
         "$APPDIR/poteplay.png" "$APPDIR/.DirIcon" \
         "$APPDIR/usr/share/icons/hicolor/512x512/apps/poteplay.png"; do
  if [ ! -s "$f" ]; then
    echo "AppDir incompleto, faltando: $f" >&2
    exit 1
  fi
done
grep -qx 'Icon=poteplay' "$APPDIR/poteplay.desktop"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
HERE="$(dirname "$(readlink -f "$0")")"
# libmpv embutido (completo, com codecs) sempre primeiro: o do
# sistema pode vir sem codecs e quebrar o player.
export LD_LIBRARY_PATH="$HERE/usr/bin/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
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
