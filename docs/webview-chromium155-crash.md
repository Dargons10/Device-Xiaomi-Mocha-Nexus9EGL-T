# WebView (Chromium 155) crashea el navegador en mocha — diagnóstico y fix

**Fecha**: 2026-12-07 · **Dispositivo**: Xiaomi Mi Pad 1 (mocha, Tegra K1 T124/GK20A)
**Build afectado**: `20.0-20261205-UNOFFICIAL-mocha` (y cualquier build con el prebuilt actual del sync)

## Síntoma

`org.lineageos.jelly` (y cualquier app con WebView) muere **2-10 s después de
cargar una página**: `SIGTRAP / TRAP_HWBKPT` en el hilo `Chrome_InProcGp` o en
el `RenderThread`, con el backtrace íntegramente dentro de
`/system/product/app/webview/webview.apk!libwebviewchromium.so`.

Evidencia capturada el 2026-12-07:

- 8 tombstones de Jelly entre 13:31 y 13:45 (`/data/tombstones/tombstone_01..07,09`)
  + repro en vivo a las 22:13-22:14 (3 crashes: 2×`Chrome_InProcGp`, 1×`RenderThread`).
- Todos comparten el mismo frame raíz: `#00 pc 0310a2f0 libwebviewchromium.so`
  (offset de fichero 0xd1b000, BuildId `15456417fbfa0125579cea4ab3607171b8ebc8bf`).
- Desensamblado del `.so` (stripped, solo `.dynsym`) en `0x310a2f0`:
  `bkpt 0x0000; udf #0` — el patrón de `IMMEDIATE_CRASH()`/`__builtin_trap()` de
  Chromium: un CHECK fallido sin mensaje (no llega nada a logcat).
- El crash solo ocurre cuando la página **se composena de verdad con GL**: con el
  dispositivo bloqueado (keyguard) Jelly sobrevive 6 sesiones; al desbloquear,
  muere en segundos. En `RenderThread` el camino es
  `GLFunctorDrawable::onDraw → WebViewFunctor::drawGl → draw_gl (plat_support) → libwebviewchromium.so`.

## Causa raíz

El prebuilt del sync (`external/chromium-webview`, sincronizado en octubre) es
**Chromium 155.0.8059.39** (diciembre 2026, `targetSdk=37`). mocha tiene una GPU
Tegra K1 GK20A (Kepler, 2014) con el driver EGL/GL de la época Android 4.x
(`libEGL_tegra_impl`, 334.00, GLES 2.0). El pipeline GL de Chromium 155 exige
capacidades que ese driver no da y lo detecta con un CHECK fatal en vez de
degradar a renderizado por software. No hay knob de framework para inyectar `--disable-gpu` en
WebView (comprobado: `WebViewFactory`, `loader.cpp`, `GraphicsEnvironment` no
ofrecen mecanismo), y la lista de blocklist de GPU va compilada en el `.so`.

## Fix (verificado en dispositivo)

**Mecanismo de permanencia (2026-12-07, tras comprobar que `repo sync` pisaba
la sustitución directa)**: `external/chromium-webview` son 5 proyectos git
independientes (`patches`, `prebuilt/arm`, `prebuilt/arm64`, `prebuilt/x86`,
`prebuilt/x86_64`), así que ni el APK sustituido a mano ni una commit local
sobreviven a un sync. La solución versionada es:

1. **Blob del APK en el repo device**: `device/xiaomi/mocha/prebuilt/webview132.apk`
   = Chromium 132.0.6834.122 (época A12, md5 `279f14cb0de9fe9538f58e070877bb39`,
   90236172 bytes; procedencia: `mocha-f2/out-spill-20261120/obj/APPS/webview_intermediates/package.apk`).
2. **Parche de registro** `patches/external/chromium-webview/patches/0001-arm-uses-mocha-validated-webview-132-prebuilt.patch`
   (BASE `3847f83c25fa`): en `os_pickup.mk`, para `my_src_arch == arm`, redirige
   `LOCAL_SRC_FILES` al blob del repo device. Los prebuilts sync (155) quedan
   intactos y limpios; `prebuilt/arm` ya no se usa en builds arm.
3. El build re-firma el blob con `$(DEFAULT_SYSTEM_DEV_CERTIFICATE)` (normal:
   el md5 del `out/` nunca coincide con el del fuente). Solo afecta a arm —
   mocha es arm 32 bits; arm64/x86/x86_64 no se usan.

`install.sh` re-aplica el parche tras cada sync y la puerta `check.sh`
(`registry_gate.mk`, prerequisito de `droid`) bloquea el build si el parche
falta, así que la sustitución es imposible de perder sin que el build se queje.

**Validación en mocha (2026-12-07 22:19-22:25)**: WebViewFactory carga
`132.0.6834.122`; Jelly renderiza la página de prueba (fondo `#222222`, cajas
rojo/azul, canvas animado — verificado por píxeles del screenshot); 5 sesiones
con scroll/interacción: **0 crashes**.

Descartado por el camino (por si alguien se tenta):

- `pm install -r -d` del 132 como update del system app: funciona un raton, pero
  **PackageManager revierte el downgrade en cada boot** ("System package
  updated; 683412200 --> 805903900 ... Retain data") y deja el provider en
  "No WebView installed" hasta reinstalar. La vía buena es pisar el APK de
  `/system/product/app/webview/webview.apk` (o el prebuilt del árbol).
- `ro.egl.skip_release_thread=true` ya está activo (parche 0004 del registro) y
  el preload inline de `RenderThread` (parche 0006) ya está en el árbol: ninguno
  de los dos evita este crash (el CHECK es de capacidades GL, no de la carrera
  de preload que arreglaron esos parches).

## Guardas

- `tools/check-webview-prebuilt.sh`: comprueba que el blob del repo device
  (`prebuilt/webview132.apk`) sigue siendo el 132 y que el parche de registro
  existe + está aplicado en `os_pickup.mk`.
- La puerta del registro (`check.sh` vía `registry_gate.mk`) ya garantiza en
  cada build que el parche está aplicado; el script es la comprobación
  rápida fuera de build.
- El APK 155 original quedó respaldado en `/tmp/webview155_prebuilt_orig.apk`
  (host, efímero) y es el que tiene `prebuilt/arm` en git (commit `170e899`),
  por si se quiere volver atrás: basta con quitar el parche del registro
  (`uninstall.sh`) y el build vuelve al 155 sync.

## Pendiente (si algún día se quiere volver a Chromium nuevo)

- Buscar el CHECK exacto: haría falta el `.so` con símbolos de Chromium 155
  (el del APK está stripped; solo hay JNI obfuscados `Java_J_N_*`).
- Alternativa: que el build inyecte `--disable-gpu`/SwiftShader al provider
  (Chromium trae SwiftShader compilado: `enable-unsafe-swiftshader` está en las
  strings del `.so`) — requeriría parchear el lado Chromium del APK o el
  `WebViewFactory` para pasar switches, y hoy no hay mecanismo.