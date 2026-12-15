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

# libmpv (player) e dependências: o PC do usuário pode não ter.
# Copia o fechamento de libs do plugin, fora o núcleo do sistema.
mkdir -p "$APPDIR/usr/bin/lib"
{ echo "$(ldconfig -p | awk '/libmpv\.so\.2 / {print $NF; exit}')"
  ldd "$(ldconfig -p | awk '/libmpv\.so\.2 / {print $NF; exit}')" \
    2>/dev/null | awk '/=> \// {print $3}'
} | sort -u | while read -r lib; do
  case "$(basename "$lib")" in
    libc.so*|libm.so*|libdl.so*|libpthread.so*|librt.so*|ld-linux*) ;;
    *) cp -nL "$lib" "$APPDIR/usr/bin/lib/" 2>/dev/null || true ;;
  esac
done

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

ARCH=x86_64 "$TOOL" --appimage-extract-and-run "$APPDIR" "PotePlay-x86_64.AppImage"
echo "Gerado: PotePlay-x86_64.AppImage"
