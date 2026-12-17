#!/usr/bin/env bash
# Smoke test do AppImage: extrai, confere ldd sem "not found" e sobe
# o app no Xvfb por alguns segundos. Uso: tool/smoke-test.sh [AppImage]
set -uo pipefail
cd "$(dirname "$0")/.."
IMG="${1:-PotePlay-x86_64.AppImage}"
[ -f "$IMG" ] || { echo "SMOKE FALHOU: $IMG não existe"; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$IMG" "$WORK/app.AppImage"
(cd "$WORK" && ./app.AppImage --appimage-extract >/dev/null 2>&1) \
  || { echo "SMOKE FALHOU: não extraiu"; exit 1; }
BIN="$WORK/squashfs-root/usr/bin"
[ -x "$BIN/poteplay" ] || { echo "SMOKE FALHOU: binário ausente"; exit 1; }

FAIL=0
for target in "$BIN/poteplay" "$BIN/lib/libmpv.so.2" "$BIN/lib/libavcodec.so.60"; do
  [ -e "$target" ] || continue
  MISSING="$(LD_LIBRARY_PATH="$BIN/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" ldd "$target" 2>/dev/null | grep 'not found' || true)"
  if [ -n "$MISSING" ]; then
    echo "SMOKE FALHOU: libs faltando em $(basename "$target"):"
    echo "$MISSING"
    FAIL=1
  fi
done
[ "$FAIL" = 0 ] && echo "ldd: nenhuma lib faltando (poteplay, libmpv, libavcodec)"

# Versão dentro do pacote: a 0.0.18 saiu com build antiga embutida
# (libapp.so dizia 0.0.17). Nunca mais: a string da versão atual
# (lib/app_version.dart) tem que estar no libapp.so extraído.
VERSION="$(grep -oE "appVersion = '[^']+'" lib/app_version.dart | grep -oE "[0-9]+\.[0-9]+\.[0-9]+")"
LIBAPP="$BIN/lib/libapp.so"
if [ -z "$VERSION" ]; then
  echo "SMOKE FALHOU: não li appVersion de lib/app_version.dart"
  FAIL=1
elif [ ! -f "$LIBAPP" ]; then
  echo "SMOKE FALHOU: libapp.so ausente no pacote"
  FAIL=1
elif [ "$(strings "$LIBAPP" | grep -cF "PotePlay $VERSION")" -gt 0 ]; then
  echo "versão no pacote confere: PotePlay $VERSION dentro do libapp.so"
else
  echo "SMOKE FALHOU: libapp.so não contém 'PotePlay $VERSION' (build antiga empacotada?)"
  strings "$LIBAPP" | grep -oE "PotePlay 0\.[0-9]+\.[0-9]+" | sort -u | head -3
  FAIL=1
fi

# Sobe no Xvfb e confere que fica vivo sem erro de lib/codec.
LOG="$WORK/run.log"
if command -v xvfb-run >/dev/null; then
  timeout 10 xvfb-run -a -s "-screen 0 1280x800x24" \
    "$WORK/squashfs-root/AppRun" >"$LOG" 2>&1
  CODE=$?
  if [ "$CODE" = 124 ]; then
    echo "processo vivo após 10s no Xvfb (timeout encerrou)"
  else
    echo "SMOKE FALHOU: processo saiu sozinho (código $CODE)"
    tail -5 "$LOG"
    FAIL=1
  fi
  if grep -qiE 'error while loading shared libraries|libmpv.*(fail|error)|no such codec|codec.*not found' "$LOG"; then
    echo "SMOKE FALHOU: erro de lib/codec no log:"
    grep -iE 'error|codec' "$LOG" | head -5
    FAIL=1
  fi
else
  echo "xvfb-run ausente: pulando teste de subida"
fi

# Sonda HLS público de teste (playlist da Apple): confirma que o
# caminho de live responde; sem rede na VM, só avisa.
HLS_TEST="https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8"
if command -v curl >/dev/null; then
  if curl -fsSL --max-time 15 -A "PotePlay/0.0.16" "$HLS_TEST" 2>/dev/null | grep -q "#EXTM3U"; then
    echo "HLS público de teste respondeu (playlist ok)"
  else
    echo "aviso: HLS público não respondeu (rede da VM?) — não é falha do app"
  fi
fi

[ "$FAIL" = 0 ] && echo "SMOKE OK: $IMG" || echo "SMOKE FALHOU: $IMG"
exit "$FAIL"
