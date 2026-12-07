#!/bin/bash
# Verifica que el prebuilt de WebView (arm) sigue siendo el que necesita mocha.
#
# mocha (Tegra K1 GK20A + driver EGL 334.00 ~2014, GLES 2.0) NO puede con el
# Chromium 155 que trae el sync actual de external/chromium-webview: el hilo
# Chrome_InProcGp / RenderThread muere con SIGTRAP (bkpt+udf = IMMEDIATE_CRASH
# de Chromium) en el offset 0x310a2f0 de libwebviewchromium.so apenas se
# composena la primera página con GL. Evidencia y análisis completos en
# docs/webview-chromium155-crash.md.
#
# El prebuilt arm se sustituyó por el Chromium 132.0.6834.122 de la época A12
# (validado: 5+ sesiones con interacción, 0 crashes). Un 'repo sync' de
# external/chromium-webview PISA este fichero: este script lo detecta.
#
# Uso:  bash device/xiaomi/mocha/tools/check-webview-prebuilt.sh
# Sale 0 si el prebuilt es el correcto, 1 si fue pisado por un sync.

set -u
TREE="$(cd "$(dirname "$0")/../../../.." 2>/dev/null && pwd)"
[ -n "$TREE" ] || { echo "no sé dónde está el árbol"; exit 2; }

APK="$TREE/external/chromium-webview/prebuilt/arm/webview.apk"
WANT_MD5="279f14cb0de9fe9538f58e070877bb39"
WANT_SIZE=90236172

if [ ! -f "$APK" ]; then
    echo "FALTA: $APK"
    exit 1
fi

MD5="$(md5sum "$APK" | awk '{print $1}')"
SIZE="$(stat -c %s "$APK" 2>/dev/null || wc -c < "$APK")"

if [ "$MD5" = "$WANT_MD5" ]; then
    echo "OK: prebuilt webview arm = Chromium 132.0.6834.122 (md5 $MD5)"
    exit 0
fi

echo "AVISO: external/chromium-webview/prebuilt/arm/webview.apk YA NO es el 132!"
echo "  md5 actual : $MD5"
echo "  md5 esperado: $WANT_MD5 (Chromium 132.0.6834.122, $WANT_SIZE bytes)"
echo
echo "Un repo sync lo ha pisado con el Chromium 155, que hace crashear el"
echo "navegador en esta GPU (ver docs/webview-chromium155-crash.md)."
echo "Recupera el APK 132 desde el árbol A12:"
echo "  <padre-de-lineage-20.0>/mocha-f2/out-spill-20261120/obj/APPS/webview_intermediates/package.apk"
echo "cópialo a external/chromium-webview/prebuilt/arm/webview.apk y vuelve a"
echo "ejecutar este script. (El respaldo /tmp/webview155_prebuilt_orig.apk es el"
echo "155 original, solo de referencia.)"
exit 1