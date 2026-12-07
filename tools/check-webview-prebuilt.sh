#!/bin/bash
# Verifica que la solución del navegador de mocha está entera:
#   1. Blob del Chromium 132 en el repo device (prebuilt/webview132.apk).
#   2. Parche de registro que redirige arm a ese blob (external/chromium-webview
#      son proyectos git de LineageOS que repo sync repone; el parche es la
#      forma versionada de sobrevivir al sync).
#   3. El parche está aplicado en el árbol (os_pickup.mk con el redirect).
#
# Contexto completo (por qué el 155 crashea y por qué el 132):
#   docs/webview-chromium155-crash.md
#
# Uso:  bash device/xiaomi/mocha/tools/check-webview-prebuilt.sh
# Sale 0 si todo está OK, 1 si algo falta.

set -u
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TREE="$(cd "$SCRIPT_DIR/../../../.." 2>/dev/null && pwd)"
[ -n "$TREE" ] || { echo "no sé dónde está el árbol"; exit 2; }

WANT_MD5="279f14cb0de9fe9538f58e070877bb39"
BLOB="$TREE/device/xiaomi/mocha/prebuilt/webview132.apk"
PATCH_DIR="$TREE/device/xiaomi/mocha/patches/external/chromium-webview/patches"
PATCH="$PATCH_DIR/0001-arm-uses-mocha-validated-webview-132-prebuilt.patch"
MK="$TREE/external/chromium-webview/patches/os_pickup.mk"
FALLOS=0

# 1) blob
if [ ! -f "$BLOB" ]; then
    echo "FALTA el blob: $BLOB"
    FALLOS=1
else
    MD5="$(md5sum "$BLOB" | awk '{print $1}')"
    if [ "$MD5" = "$WANT_MD5" ]; then
        echo "OK blob: prebuilt/webview132.apk = Chromium 132.0.6834.122"
    else
        echo "FALLO blob: md5 $MD5 != $WANT_MD5 (no es el 132 validado)"
        FALLOS=1
    fi
fi

# 2) parche + BASE en el registro
if [ ! -f "$PATCH" ] || [ ! -f "$PATCH_DIR/BASE" ]; then
    echo "FALTA el parche/BASE del registro en patches/external/chromium-webview/patches/"
    FALLOS=1
else
    echo "OK registro: parche 0001-arm-uses-mocha-validated-webview-132-prebuilt + BASE presentes"
fi

# 3) parche aplicado en el árbol
if [ ! -f "$MK" ]; then
    echo "FALTA $MK (¿repo sync a medias?)"
    FALLOS=1
elif grep -q "webview132.apk" "$MK"; then
    echo "OK árbol: os_pickup.mk tiene el redirect arm -> blob del repo device"
else
    echo "AVISO: el parche NO está aplicado en os_pickup.mk (repo sync lo repuso)."
    echo "       Recupera con:  sh device/xiaomi/mocha/patches/install.sh"
    FALLOS=1
fi

[ "$FALLOS" = "0" ] && { echo "TODO OK: navegador webview permanente."; exit 0; }
echo
echo "Revisa docs/webview-chromium155-crash.md (sección Fix) para restaurar."
exit 1