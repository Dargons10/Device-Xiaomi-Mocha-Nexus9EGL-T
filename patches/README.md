# Parches de plataforma para mocha (LineageOS 20.0 / Android 13)

## PORT A 20.0 (A13) — estado del registro: 25 repos / 31 parches, BROKEN=0 RESIDUAL=0 UNREG=0

La cadena esta **portada y verificada contra el HEAD de las ramas `lineage-20.0`** (2026-11-25).
Que cambio con respecto al registro 19.1 que esta arriba describe:

* **Todos los ficheros `BASE` re-anclados** al commit de A13 de cada repo. Con los `BASE` de A12
  (21 de 25 inexistentes en las ramas 20.0) `verify.sh` no podia sembrar y devolvia
  `BROKEN=20 RESIDUAL=24` falsos. Comprueba: `cat patches/<repo>/BASE; git -C <repo> rev-parse HEAD`.
* **`system/bt` ya no existe en A13** (la pila paso a `packages/modules/Bluetooth`, APEX
  `com.android.btservices`). Sus dos parches se re-ubicaron en
  `patches/packages/modules/Bluetooth/` con prefijo `system/`: `0001-a2dp-no-crear-LDAC-sin-libldacBT`
  y `0002-no-abortar-sin-planificacion-RT` (en A13 los tres `LOG(FATAL)` estan dentro de
  `#if defined(OS_ANDROID)`; el de `hci_layer.cc` ya no existe). El directorio viejo se retiro
  del registro y queda en `system/bt.disabled/`.
* **`build/make` entra en el registro** con `0001-no-usar-brotli-en-el-block-diff-OTA` (el apaño
  estaba en el arbol sin registrar; `check.sh` no lo veia porque solo miraba los repos del registro).
* **`lineage-sdk` se jubila** a `lineage-sdk.disabled/`: A13 ya trae la guarda nula
  (`isSupported()` -> `mChargingControl != null` + cortocircuito en `isChargingModeSupported`).
* **`frameworks/base` deja 6 ficheros**: biometria (`BiometricPrompt`/`PromptInfo`), MMS
  (`MmsManager`, `IMms.aidl`, `MmsServiceBroker`) y `TelephonyPermissions`. No es una perdida:
  A13 los trae de serie (`callingUser` en `IMms.aidl`, `enforceShellOnly`/`isShell`,
  `mClassNameIfItIsConfirmDeviceCredentialActivity` en `PromptInfo`).
* **`frameworks/av`**: `Camera3Device.cpp` -> `services/camera/libcameraservice/device3/hidl/HidlCamera3Device.cpp`
  (A13 divide el dispositivo en AIDL/HIDL) y cae `media/libaudiohal/impl/DevicesFactoryHalHybrid.cpp`
  (A13 reescribe la fabrica de HAL de audio). Se repone el macro `ALIGN32` que A13 quito de
  `C2SoftAvcDec.h` (sin el, `use of undeclared identifier 'ALIGN32'` en 4 sitios).
* **`system/core`**: la cadena `0001..0005` se **colapso en un cumulativo**
  (`0001-cgroups-legacy-kernel-y-zygote-ld-preload-cumulative`, 26 hunks/6 fich) porque A13 reordeno
  `libprocessgroup`, `task_profiles.json` (UClamp/FreezerState/cpuset) y `init.rc`; `add_root`
  sigue aparte. La version 19.1 de la cadena queda en `system/core.disabled/`.
* **`hardware/lineage/interfaces`**: A13 **elimino `power/`** del repo, asi que el parche pasa a ser
  aditivo y obligatorio (lo necesitan `hidl/power/Android.bp` y `manifest.xml:182`).
* Herramientas: `MISSING-REPO` ahora **cuenta como fallo** (antes un repo desaparecido pasaba como
  bueno: asi es como los parches de BT quedaron invisibles), y `verify.sh`/`check.sh` usan
  `git status --porcelain -uall` (sin `-uall` un directorio nuevo aparece colapsado como `power/`
  y produce UNREG falsos).

### Como se recupero el trabajo A13 (2026-11-25)

El port A13 vivido el 24/25-nov estaba **solo en los arboles de trabajo** (nunca commiteado) y se
perdio con un `git reset` del DT a las 2026-11-25 20:32:46; `git fsck --lost-found` no encontro
objetos. Se reconstruyo con tres fuentes:

1. Las copias `.discard-<parche>.<fecha>` que `regenerate.sh` deja en cada directorio (estan fuera
   del registro porque no acaban en `.patch`). Las versiones `20261125-074531` de `frameworks/av`
   (70 hunks) y `frameworks/base` (14 hunks) y la `20261124-152032` de `frameworks/native`
   (43 hunks) **eran las adaptadas a A13 y aplican limpias**: son las que estan activas ahora.
2. Los artefactos del ultimo build A13 valido
   (`out/…/target_files_intermediates/lineage_mocha-target_files-eng.dargons10/`): de ahi salieron
   `cgroups.json`, `task_profiles.json` e `init.rc` ya resueltos para A13 + 3.10.
3. Re-port manual de lo demas (`processgroup.cpp`, `service_utils.cpp`, `dng_sdk`, `Trebuchet`,
   `vendor/lineage`, `broadcom/wlan`, BT).

**Regla para no repetir el desastre:** cada cambio de plataforma va commiteado en su repo y las
ramas se suben. Un worktree sucio sin `git stash` es invisible para `git fsck`.

### Comprobacion hecha en esta pasada (A13)

* `sh patches/install.sh` -> `applied=19 ya_aplicados=12 fallos=0`.
* `sh patches/check.sh` -> `cadenas OK=25 repos procesados=25 BROKEN=0 RESIDUAL=0 UNREG=0`.
* `m soong_analysis` (analisis kati+soong completo): sin errores de modulos.
* Compilacion de los modulos tocados por los parches: ver notas del arbol
  `notes_auditoria_20.0.md` (se actualiza con el resultado).

Ademas se corrigieron en el DT las secuelas del reset que el build delataba: 16 modulos inexistentes
en `mocha.mk` (`*_system` de HIDL, `setup_fs`, `xaplay`, `timekeep`/`TimeKeep`, `power.tegra`,
`ussr_setup`/`ussrd.conf`/`init.ussrd.rc`, `libprotobuf_shim`, `configstore@1.1-impl`,
`allocator@3.0-impl`/`@4.0-impl`, `media.omx@1.0-impl`, `nvphsd.tn8.conf` -> `nvphsd.conf`),
`audio.a2dp.default` (en A13 es `apex_available` del APEX de Bluetooth y kati lo rechaza en
`platform_availability_check.mk`) y `libhidl/Android.mk` (colisiona con `hardware/lineage/compat`;
ya estaba renombrado a `Android.mk.descartado-en-20.0` pero el reset lo habia revived).

### Arranque A13 conseguido (2026-11-28): que parches de plataforma hizo falta

El A13 compilaba y empaquetaba pero se paraba en el logo/animacion. Trazando init (ver
`tools/diagnostico/README.md`, la traza cruda en la particion USP), la cadena de culpables fue:

1. **`frameworks/libs/net` (repo NUEVO en el registro)** —
   `0001-bpfmap-no-abort-sin-bpf-en-kernel-3.10.patch`. Este kernel no tiene syscall `bpf()`
   (ENOSYS) ni bpffs, y el constructor de `bpf::BpfMap(path, flags)` hacia `abort()` cuando
   `mapRetrieve()` fallaba. Eso mataba **`gpuservice`** (crash-loop cada 5 s) y, lo que era el
   bloqueo real, **`system_server`** via `libmeminfo` (`Debug.getGpuTotalUsageKb` ->
   `ReadProcessGpuUsageKb`): al morir system_server, init relanza zygote, y el dexopt del primer
   arranque empezaba de cero en bucle infinito. El propio AOSP lo admite en el comentario
   ("Normally we should return an error here instead of calling abort"): se deja el objeto
   invalido y los llamadores ya comprueban `isValid()`.
2. **`frameworks/native`** (parche unico regenerado, ahora 10 fich): anadido de
   `services/gpuservice/gpuwork/GpuWork.cpp` -> `initialize()` sale limpio si no hay `/sys/fs/bpf`
   (el ctor de `BpfMap` tambien abortaba alli).
3. **`system/netd`** (renombrado a `0001-netd-legacy-kernel-nflog-bpf-cgroup.patch`, 6 fich):
   ademas del nflog de siempre, (a) `main.cpp`: la ausencia de **cgroup v2** ya no es `exit(1)`
   (en 3.10 no existe; y `netd.rc` tiene `onrestart restart zygote`, o sea: framework muerto en
   bucle) y (b) `BandwidthController.cpp`: fuera las 4 reglas `-m bpf --object-pinned ...`
   porque `ip6tables-restore` (1.8.7 legacy) no tiene el match `bpf` en este kernel
   ("Couldn't match `bpf`" -> `Failed to initialize BandwidthController` -> netd sale con 1).
4. **`system/core`**: `copy /system/etc/prop.default /dev/urandom` comentado (el fichero no existe
   en este system.img y init abortaba al procesar esa accion) y logcat persistente de logd
   activado en `on early-init` (sin adb por USB, es el unico modo de leer un arranque).

Y del DT (no del registro de parches):

* **JIT de ART fuera por ahora**: `setprop dalvik.vm.usejit false` en `initfiles/init.tn8.rc`.
  system_server peta con SIGSEGV (null deref) en `mspace_malloc` <- `JitMemoryRegion::AllocateCode`
  (libartd): la creacion del mspace de la region de codigo JIT falla en este kernel 3.10 de 32 bits
  y ART no comprueba el resultado. Hay que ponerlo con `setprop`, NO en `build.prop`:
  `build/make/target/product/runtime_libart.mk` pone `usejit=true` despues y en `build.prop` gana
  la ultima linea.
* **Bluetooth HAL a 1.1**: `android.hardware.bluetooth@1.1-service` (AOSP, enlaza nuestro
  `@1.0-impl`) + `manifest.xml` a 1.1. El stack de A13 pide `IBluetoothHci@1.1` SIEMPRE y solo
  despues hace fallback a 1.0; si el manifest solo declara 1.0, hwservicemanager intenta arrancar
  el 1.1 como HAL perezoso (>500 ms) y la alarma `LOG_ALWAYS_FATAL` de
  `system/gd/hal/hci_hal_android_hidl.cc` aborta `com.android.bluetooth` en bucle.
* **Bluetooth, tres capas mas (28-11 tarde)**: con el HAL 1.1 registrado el stack seguia
  abortando. Tres causas distintas, tres parches:
  - `packages/modules/Bluetooth/0003-mas-tiempo-para-obtener-el-hal-de-bt.patch`: la alarma
    `LOG_ALWAYS_FATAL` de `hci_hal_android_hidl.cc` daba 500 ms a `ITransport::open`+get+saludo
    en un solo hilo; en esta plataforma (transporte ttyTHS2 a 3 Mbaudios, arranque UIM del combo
    BCM4350, `uim` en crash-loop: 259 relanzamientos en un arranque) no llega. Subido a 10 s con
    medida en la nota.
  - `packages/modules/Bluetooth/0004-btaa-apagado-sin-hal-vendor-ni-ebpf.patch`: el defecto
    `btaa_hci = true` de `system/gd/rust/common/src/init_flags.rs` anade el modulo
    `ActivityAttribution`, cuyo `Start()` espera una interfaz de extension del HAL vendor que
    el HAL Broadcom no expone -> `FATAL: assertion 'init_status == std::future_status::ready'
    failed - Can't start stack, last instance: starting Btaa Module` y bucle de abortos de
    `com.android.bluetooth` (cinco procesos en 40 s, 16:27:49-16:28:15). Esa tabla Rust es la
    fuente unica que consultan C++ y Rust por FFI, asi que apagarla aqui cubre `stack.cc` y
    `shim::init_activity_attribution()`. BTIA/BTAA ademas apoya su contabilidad en eBPF.
  - `hardware/interfaces/0006-bluetooth-impl-se-instala-en-vendor-lib.patch`: el
    `@1.0-impl` llevaba `relative_install_path: "hw"` y el enlazador del binario 1.1 no lo
    encontraba en `target/vendor/lib/hw` -> `CANNOT LINK EXECUTABLE ... library
    "android.hardware.bluetooth@1.0-impl.so" not found`.
  Y del DT: `init.comms.rc` pasa `uim` a `disabled`+`oneshot` arrancado por
  `on property:init.svc.vendor.bluetooth-1-1=running`. Con `class late_start` a secas init lo
  relanzaba cada ~5 s (259 veces por arranque) y cada intento vuelve a tocar el rfkill/UART del
  combo BCM4350: coincidia con `wl_notify_connect_status: link down ... reason=2` que cortaba una
  conexion Wi-Fi ya asociada y con IP asignada.
* **Wi-Fi "Obteniendo IP" para siempre**: `packages/modules/Connectivity` aplica interfaz y rutas
  de la red antes de que exista en netd (`NetworkAgent.connected()` manda link-properties y
  capacidades y solo despues `transitionTo(CONNECTED)`, y `networkCreate()` se llama en
  `updateNetworkInfo(CONNECTED)`), y sin `bpf()` en el kernel la red nunca acaba de declararse
  CONNECTED. netd respondia `no such netId 105` -> `ServiceSpecificException: Machine is not on the
  network (code 64 = ENONET)` en `networkAddRouteParcel`: habia lease DHCP
  ("ACK: your new IP /192.168.1.188", "Confirmed lease") pero CERO rutas. Anadido a
  `system/netd/0001-netd-legacy-kernel-nflog-bpf-cgroup.patch`: `ensureNetworkLocked()` crea la red
  fisica por adelantado (PERMISSION_NONE) desde `addInterfaceToNetwork()` y `modifyRoute()` (que
  pasa de lock de lectura a escritura), y `createPhysicalNetworkLocked()` la *adopta* aplicando el
  permiso real cuando el framework la crea despues, en vez de devolver -EEXIST.

* **adb**: `ro.adb.nonblocking_ffs` ya no existe en A13 (fuera del mk). El adb por USB esta roto
  por el AIO del `f_fs` de 3.10 (ver `tools/diagnostico/README.md`); mientras se retropalpa el AIO
  o se parchea `adbd`, `initfiles/init.tn8.rc` pone `service.adb.tcp.port 5555` y se trabaja con
  `adb connect <ip>:5555`.

Resultado medido en la tableta: `BOOT_COMPLETED` alcanzado, `netd/zygote/gpu/credstore/HWC/SF`
en `running` y 0 crashes en la ventana de 120 s (antes: abort de `system_server` y dexopt
reiniciandose cada ~2-4 min).

**Regla de higiene**: la instrumentacion de init NO entra en el registro. Vive en
`tools/diagnostico/system-core-traza-init.patch` y se aplica/quita con `git apply` / `git apply -R`
desde la raiz del arbol.

---

Aplicar con `sh device/xiaomi/mocha/patches/install.sh` **antes** de compilar. Funciona
desde cualquier directorio y la lista de repos se **deriva del propio directorio**
(cualquier subcarpeta con `*.patch` entra), así que añadir un parche nuevo no requiere
tocar ningún script. Dentro de cada repo aplica en **orden numérico** y detecta si un
parche ya está aplicado con `git apply --check -R`.

Los directorios `*.disabled/` (`frameworks/av.disabled`, `frameworks/base.disabled`,
`frameworks/native.disabled`, `kernel/xiaomi/mocha.disabled`) **no se aplican**: guardan
parches sustituidos, conservados como documentación del porqué existían.

Cada repo puede tener un fichero `BASE` con el commit sobre el que se generó su(s)
parche(s). `verify.sh` lo usa como estado de partida para demostrar que la cadena reproduce
el árbol exacto.

Cada parche lleva cabecera `Subject:` y, en el cuerpo, **por qué** hace falta en
este hardware (kernel 3.10 Tegra + blobs NVIDIA stock de Android 4/5 + blobs
Broadcom). No borrar los comentarios: son el historial de por qué existe cada uno.

## Orden de aplicación dentro de cada repo (importante)

- `system/core`: `0001` (LD_PRELOAD en zygote32) → `0002` (guard cgroup2 uid) →
  `0003` (cgroups.json v1-only) → **`0004` (perfiles cgroup para kernel 3.10)** →
  **`0005` (writepid con controladores no configurados)** → `add_root`.
  `0004` se generó sobre el árbol ya modificado por `0003`: si se aplica `0004`
  sin `0003`, el contexto de `cgroups.json` no cuadra.
- `frameworks/base`: **un único parche cumulativo**
  `0001-mocha-framework-changes-cumulative`, generado desde `f4467403550e` (el merge
  upstream sobre el que están nuestros 7 commits) hasta el árbol de trabajo actual: cubre a
  la vez los cambios commiteados y los 5 ficheros aún sucios. Los `0001..0008` granulares
  están en `frameworks/base.disabled/` porque describían cambios **ya commiteados**: aplicados
  «directo» sobre `HEAD` rompían la cadena (así se detectó el problema).

## Índice rápido

| repo | parche | motivo corto |
|---|---|---|
| `system/core` | `0001-init-zygote32-ld-preload-shim` | A12 no consume `TARGET_LD_SHIM_LIBS`; hay que inyectar `LD_PRELOAD` de `libshadowcache_intercept.so` en zygote |
| `system/core` | `0002-cgroup2-uid-creation-guard` | no intentar crear grupos uid en jerarquía v2 inexistente |
| `system/core` | `0003-cgroups-json-v1-only` | quita el bloque `Cgroups2` (`/sys/fs/cgroup` es sysfs en 3.10) |
| `system/core` | **`0004-legacy-kernel-cgroup-profiles`** | `CONFIG_CPUSETS`/`CONFIG_BLK_CGROUP`/schedtune/freezer-v2 no existen → 574 fallos de `JoinCgroup` por arranque; también limpia los bloques equivalentes de `rootdir/init.rc` |
| `system/core` | **`0005-init-skip-unconfigured-cgroup-writepid`** | `WritePidToFiles()` abortaba en el primer destino inválido y perdía el grupo `/dev/cpuctl` real del servicio |
| `bionic` | `0001-arm-expose-aeabi-and-fixdf-symbols-in-libm-map` | el repo git es `bionic` (no `bionic/libm`): el parche va registrado bajo `patches/bionic/` con rutas relativas a la raíz de `bionic`. `LIBC_DEPRECATED` deja de ser `arm platform-only` para que los blobs stock enlacen `__aeabi_*`/`__fix*di`. Antes estaba mal registrado y `verify` lo marcaba RESIDUAL |
| `frameworks/native` | **`0001-libui-libbinder-legacy-abi-and-sf-shims`** | parche único generado con `git format-patch` del commit local `2d0a6820be` (120-byte `GraphicBuffer`, 48-byte `Parcel`, shims de `Surface.cpp` y `main_surfaceflinger.cpp`, sonda gralloc limitada por propiedad). Sustituye a `0002`/`0004`/`0004`/`0005`/`0006`, que **solapaban 7 ficheros entre sí y tenían dos `0004`** (ver `notes_parcel_abi_48b.md`) |
| `hardware/interfaces` | `0001-camera-and-hwc2-changes`, `0002-preserve-tegra-gralloc-handle-references`, `0003-camera-provider-legacy-framework-binder`, `0004-allocator-passthrough-sanitize-usage` | HAL legacy Tegra (cámara, composer 2.1, allocator) |
| `hardware/interfaces` | **`0005-camera-provider-rc-preload-mocha-abi-shims`** | A12 no consume `TARGET_LD_SHIM_LIBS` y `RTLD_GLOBAL` desde `camera.tegra.so` no llega a los blobs cargados por `android_load_sphal_library` (medido 2026-10-27/28): hay que poner `setenv LD_PRELOAD` de `libmocha_cpp_shim.so:libmocha_sensor_shim.so:libshim_atomic.so` **solo** en el servicio camera provider (exportarlo globalmente rompe los binarios APEX). Mismo commit ya aplicado en el repo `hardware/interfaces` (`9a23d2779`); este parche es el registro para reconstruir el árbol desde cero |
| `frameworks/native` | **`0006-libui-120-byte-graphicbuffer-libbinder-48-byte-parcel-gui-surface-and-sf-shims`** | registro completo del commit local `2d0a6820be` (ABI de `GraphicBuffer`/`Parcel` que usan las blobs stock, shims de `Surface.cpp` y de `main_surfaceflinger.cpp`); genera ademas `libs/gui/Surface.cpp` y `services/surfaceflinger/main_surfaceflinger.cpp`, que no estaban cubiertos por `0002`/`0004`/`0005` |
| `frameworks/av` | **`0001-camera-media-codec-audio-and-camera3-changes-cumulative`** | parche único = `git diff HEAD` sobre los **21** ficheros sucios reales (`camera/Android.bp`, `camera/VendorTagDescriptor.cpp`, `CameraProviderManager.cpp`, `SoftwareRenderer.cpp`, codec2, nuplayer, audioflinger, `Camera3Device.cpp`…). Sustituye a `0004`/`0005`/`0006`, que **solapaban**: `0005` y `0006` no aplicaban después de `0004` y rompían la cadena. **Regenerado 2026-11-16**: antes cubria 19 (dejaba fuera `VendorTagDescriptor.cpp` y `CameraProviderManager.cpp`, UNREG) y su hunk de `camera/Android.bp` no reproducia el árbol (RESIDUAL) |
| `packages/apps/Camera2` | **`0001-camera2-cumulative-photo-path-resilience`** | **2026-11-16**: `git diff HEAD` sobre los 10 ficheros sucios (guardado tolerante sin EXIF, detección de módulo nulo, enumeración de cámaras legacy, `PhotoModule`/`CaptureModule` sin NPE, EXIF/compresión). Sustituye a `0001-selfie-preview-npe-fallback`, ahora en `Camera2.disabled/` |
| `frameworks/base` | **`0001-mocha-framework-changes-cumulative`** | 17 ficheros: BiometricPrompt/PromptInfo, MmsManager/IMms.aidl/TelephonyPermissions/Telephony, Notifier, DisplayPowerController, CollapsedStatusBarFragment, WindowManagerService, TaskSnapshotPersister, config.xml/symbols.xml, hwui (EglManager, RenderThread, Typeface) y `KernelSingleProcessCpuThreadReader` |
| `kernel/xiaomi/mocha` | **`0001-board-ardbeg-sensors-restore-camera-pdata-blobs`** | `of_camera_create_pdata()` (`drivers/media/platform/tegra/cam_dev/of_camera.c:476`) sólo pone `bi->platform_data` si el auxdata instala la tabla `camera_data_blob` cuyos `.name` coinciden con las claves `platformdata` del DT. Con el bloque en `#if 0` y el stub `{ {} }` los drivers `imx179`/`ov5693`/`ad5823` no poweronean y `misc_register()` nunca crea `/dev/imx179` ni `/dev/ov5693` -> 0 cámaras. Además CSIA/B/E no entran en DPD en tn8/mocha (el CSI es el camino de datos). Ver `plan_fixes_F8.md` §F9 |
| `kernel/xiaomi/mocha` | **`0002-defconfig-disable-cgroup_debug-and-debug_vm`** | `CONFIG_CGROUP_DEBUG=y` y `CONFIG_DEBUG_VM=y` estaban activos en 2 GB de RAM (comprobaciones de VM y ficheros de depuración cgroup); Abobo7 17.1 los trae desactivados. `CONFIG_ANDROID_BINDER_IPC_32BIT` NO se toca: nuestro wire binder es de 64 bits y todo el HIDL/FD-passing funciona sobre él |
| `kernel/xiaomi/mocha` | **`0003-dts-include-mocha-camera-mc-and-disable-legacy-sensors`** | `tegra124-mocha.dts` desactiva el `vi` del SoC «para evitar conflicto con nuestro mocha-vi», pero el nodo `nvidia,mocha-vi` vive en `tegra124-mocha-camera-mc.dtsi`, que **no estaba incluido** -> no hay platform device para `drivers/media/platform/tegra/v4l2/tegra_vi.c` -> no hay `/dev/video*` -> 0 cámaras. El parche incluye el dtsi, añade `clocks=<&tegra_car 20/21>` + `clock-names="mclk"` (ids del propio `tvc.dtsi`) a `imx179@10`/`ov5693@36` y desactiva en defconfig los claim legacy (`VIDEO_IMX179/OV5693/AD5823/CAMERA`) para que los clientes i2c nacidos del DT se los quede el subdev V4L2. Ver `plan_fixes_F9.md` |

| `kernel/xiaomi/mocha` | **`0004-plan-A-stock-tvc-camera-host`** | Plan A (HAL stock NVIDIA): el kernel pasa al modelo TVC/pcl -> `tegra124-mocha.dts` incluye el dtsi de cámara, se elimina el dtsi `tvc` duplicado y el defconfig activa el host TVC. Registro del commit `4d03d64aa6d` del repo del kernel |
| `kernel/xiaomi/mocha` | **`0005-dts-point-camera-include-at-an-existing-dtsi`** | el include del dtsi de cámara apuntaba a un fichero que no existe en el árbol; el include debe apuntar al dtsi real. Registro del commit `43cebb30695` |
| _`kernel/xiaomi/mocha` 0001..0005_ | _(cinco filas de arriba)_ | **ojo con estas cinco**: los cambios del kernel están **commiteados** en el repo `kernel/xiaomi/mocha`, así que esos cinco parches viven en `kernel/xiaomi/mocha.disabled/` y **no forman parte de la cadena aplicable**. Se listan aquí porque documentan el porqué (ver «Índice de estado global») |
| `external/dng_sdk` | **`0001-remove-sdk_version-from-libdng_sdk`** | `sdk_version` en `libdng_sdk` obliga a una SDK de plataforma que no encaja con este tree; sin él la lib se construye con los headers del tree. Registro del commit `04a2068` |
| `lineage-sdk` | **`0001-health-null-guard-when-HAL-absent`** | `isChargingModeSupported()` lanzaba NPE cuando el HAL de health no está (mocha no tiene HAL health propio). Registro del commit `b4f8a06d` |
| `packages/apps/Settings` | **`0002-mocha-settings-a13-fixes`** | Parche combinado de Settings A13 de mocha: (1) `hasNextButton()`/`getNextButton()` con Activity nula (prefs abiertos desde fuera del flujo de Setup) -> NPE (commit `ceaee0eefc`); (2) `ThemeOverlay.Mocha.SettingsM3` (claro + nocturno) para el tema Material3 de Settings; (3) arreglo de `SettingsHomepageActivity`. Se llamaba `0002-guard-null-Activity...`; renombrado al añadir el tema M3 |
| `packages/apps/Trebuchet` | **`0001-remove-setupImageDecoder-from-QuickstepProcessInitializer`** | el initializer llamaba a un decodificador de imágenes no disponible en la pila gráfica de T124. Registro del commit `2dd9154f56` |
| `system/libhidl` | **`0001-VINTF-race-log-spam`** | spam por la carrera de VINTF al arranque (manifest aún no publicado); solo ruido, pero inundaba logcat y ocultaba fallos reales. Registro del commit `5787785` |
| `system/bt` | **`0002-bt-rt-scheduling-FATAL-to-WARNING`** | el kernel 3.10 no permite la planificación RT que Bluetooth expects: registraba FATAL y mataba la stack; se degrada a WARNING. Registro del commit `57ce4c963` (complementa a `0001-ldac-codec-unavailable-fix`) |

> Nota de registro (2026-10-29, **sustituye a la nota anterior sobre `frameworks/av/0004`**):
> la comprobación anterior («los tres parches quedan disjuntos, `uniq -d` vacío») era **falsa**
> porque solo comparaba ficheros de forma aislada. `verify.sh` ahora **simula la cadena** (siembra
> el estado desde `BASE`, aplica los parches en orden y compara fichero a fichero contra el árbol)
> y destapó que `frameworks/av/0005` y `0006` **no aplicaban** tras `0004`, que `frameworks/base/0001`
> tampoco aplicaba (su cambio ya estaba commiteado), que `frameworks/native` tenía **7 ficheros
> solapados y dos parches `0004`**, que `frameworks/native/0006` duplicaba contenido, que
> `lmkd/0002` era un fichero **de 0 bytes** y que `bionic/libm` estaba registrado con el repo
> equivocado. Todos corregidos: `BROKEN=0 RESIDUAL=0 UNREG=0` en los 24 repos.

## Estado 2026-11-16 (Lote 1 del plan: T-01/T-02)

`check.sh` daba `BROKEN=1 RESIDUAL=1 UNREG=11`; ahora da **`BROKEN=0 RESIDUAL=0 UNREG=0` en 24 repos / 34 parches**:

- **`packages/apps/Camera2`**: `0001-selfie-preview-npe-fallback.patch` estaba **BROKEN** porque su
  contenido ya está commiteado en el repo (`903b589a2 Camera2: no morir al guardar la foto (Bitmap
  null del HAL Tegra)`, que tocó `Storage.java`, `VideoModule.java`, `PictureSizeCalculator.java`).
  Movido a `packages/apps/Camera2.disabled/` y sustituido por
  `0001-camera2-cumulative-photo-path-resilience.patch` = `git diff HEAD` sobre los **10** ficheros
  sucios reales (los 9 que estaban UNREG + `Storage.java`).
- **`frameworks/av`**: cumulativo regenerado con `git diff HEAD` (**21** ficheros). Cubre los 2 que
  faltaban y reescribe el hunk de `camera/Android.bp` (el RESIDUAL), que es donde se declara la marca
  de vendor tags que usa el wrapper del HAL.
- Herramienta nueva: **`regenerate.sh <repo>`** (rehace el cumulativo desde `BASE` si el repo lo tiene,
  o desde `HEAD`; se niega a colapsar cadenas de varios parches como `system/core`).
- Puerta nueva: **`registry_gate.mk`**, incluido al final de `mocha.mk`. Añade el phony
  `mocha-registry-check` como prerequisito de `droid` y `droid_targets` (los targets que usa
  soong_ui), así que **ningún brunch de mocha arranca** si `check.sh` falla. `m <modulo>` no lo
  ejecuta (job_module.sh lo lanza aparte y ya llama a `check.sh` antes de compilar, con
  `SKIP_PATCH_CHECK=1` para saltarlo).

## Referencia cruzada

- `notes_abobo17_analysis.md` (raíz del árbol): lista completa de los parches del
  árbol **Abobo7 `lineage-17.1`** (base r15 validada en hardware) y su estado aquí:
  portado / candidato / no aplicable.
- `plan lineage-19.1.md`: registro de fases F0..F7 con la evidencia de cada hallazgo.

## Herramientas del registro

Los cuatro scripts comparten `registry_lib.sh` (ancla la ruta a la posición del script y
deriva la lista de repos del directorio). Antes cada script tenía su **propia lista
hardcodeada** (7, 19 y 25 repos distintos, ninguno coincidente) y estaban anclados a `$PWD`:
jejecutados desde dentro de `patches/` construían rutas duplicadas, no encontraban ningún
parche y aun así imprimían `Done !`. Eso es lo que ocultó los parches rotos.

```bash
sh device/xiaomi/mocha/patches/verify.sh    # comprueba SIN tocar nada; sale !=0 si hay BROKEN/RESIDUAL/UNREG
sh device/xiaomi/mocha/patches/check.sh     # puerta antes de compilar: verify + suciedad no registrada
sh device/xiaomi/mocha/patches/install.sh   # aplica en orden numerico, idempotente
sh device/xiaomi/mocha/patches/uninstall.sh # revierte parche a parche (orden inverso) y informa del resto
sh device/xiaomi/mocha/patches/uninstall.sh --hard   # git checkout -- . && git clean -df (ojo: borra tambien lo no registrado)
sh device/xiaomi/mocha/patches/regenerate.sh <repo>  # rehacer el cumulativo de un repo desde BASE/HEAD hasta el arbol actual
sh device/xiaomi/mocha/patches/registry_gate.mk      # NO: es la puerta que mocha.mk include en el build
```

Cómo demuestra `verify.sh` que el registro reproduce el árbol, por repo:

- **modo cumulativo** (el repo tiene `BASE`): siembra en un directorio temporal la versión
  de cada fichero tal y como estaba en `BASE`, aplica la cadena **hacia delante** con
  `git apply -p1` y compara cada fichero con el árbol de trabajo → `REPRODUCIBLE`.
- **modo directo** (repo sucio, sin `BASE`): igual pero sembrando desde `HEAD`.
- **modo inverso** (todo commiteado, sin `BASE`): siembra desde `HEAD` y revierte la cadena
  en orden inverso; si funciona, el conjunto es coherente (se recomienda añadir `BASE`).

Estados: `BROKEN` (no aplica en su punto de la cadena), `RESIDUAL` (la cadena no reproduce
el árbol: hay cambios que el registro no cubre), `UNREG` (fichero modificado que no aparece
en ningún parche).

## Comprobación puntual de un parche sin aplicar nada

```bash
cd <repo> && git apply --check device/xiaomi/mocha/patches/<repo>/XXXX.patch   # aplica limpio
cd <repo> && git apply --check -R device/xiaomi/mocha/patches/<repo>/XXXX.patch # ya esta aplicado
```

Pero la comprobación individual **no prueba** que la cadena completa funcione: eso solo lo
da `verify.sh` (un parche puede pasar `--check -R` aislado y aun así romper la cadena).

## Índice de estado global (reversibilidad)

El inventario completo de **todos** los cambios de la sesión (árbol + dispositivo), con
comandos de reversión exactos por repo y por parche, está en:

```
<root del árbol>/notes_estado_cambios_20261027.md
```

Resumen de estado de los parches de kernel (2026-10-29): **los cambios del kernel van
commiteados en el repo `kernel/xiaomi/mocha`**, así que sus cinco parches se han movido a
`patches/kernel/xiaomi/mocha.disabled/` como documentación: ya no forman parte de la cadena
aplicable (formaban parte y daban `BROKEN` porque describían pasos intermedios sustituidos).
Commits reales que llevan los cambios: `4258d469855` (pdata blobs + DPD CSI),
`4d03d64aa6d` (modelo TVC/pcl + defconfig), `43cebb30695` (include del dtsi de cámara).

```bash
git -C kernel/xiaomi/mocha log --oneline -3     # los tres commits de arriba
git -C kernel/xiaomi/mocha revert 4d03d64aa6d   # volver a la ruta B (V4L2 mocha-vi)
git -C kernel/xiaomi/mocha revert 43cebb30695
# OJO: revertir 4d03d64aa6d vuelve a activar CGROUP_DEBUG/DEBUG_VM (iban en ese commit);
# los hunks estan en patches/kernel/xiaomi/mocha.disabled/0002-defconfig-*.patch
```

### 0004-plan-A-stock-tvc-camera-host.patch  (kernel)

Plan A (HAL stock NVIDIA): host de captura TVC en lugar de mocha-vi.
- `tegra124-mocha.dts`: pasa a incluir **`tegra124-mocha-camera.dtsi`** (el modelo TVC original
  de MiPad e1780 que ya está en el árbol del kernel) y re-habilita
  `vi`, `isp@54600000`, `isp@54680000` (estaban disabled para la ruta B).
- `tegra12_android_defconfig`: elimina la línea duplicada
  `# CONFIG_VIDEO_CAMERA is not set` (ganaba sobre `CONFIG_VIDEO_CAMERA=y` y TVC nunca se
  compilaba) y apaga `VIDEO_MOCHA_V4L2`, `TEGRA_VI_V4L2`, `TEGRA_CSI`, `*_V4L2` de sensores.
- Se elimina el `tegra124-mocha-camera-tvc.dtsi` escrito a mano: no tenía nodo `modules`.

**Motivo del cambio de DT (medido en vivo):** `of_camera_create_pdata()`
(`cam_dev/of_camera.c:487`) hace `of_find_node_by_name(of_node, "modules")`; sin ese nodo el
driver imprime `pcl-generic pcl-generic: module node not found` y devuelve `-ENODEV` ⇒ no se
crea `/dev/camera.pcl` ⇒ el HAL stock enumera **0 dispositivos**. El `tegra124-mocha-camera.dtsi`
de NVIDIA sí trae `camera-pcl` + `configuration = <0xAA55AA55>` + `modules` (module1 trasero
imx179+ad5823, module2 frontal ov5693, `badge_info="e1780_*_camera"`) + `profiles`
`pcl_IMX179`/`pcl_AD5823`/`pcl_OV5693` (busnum 2, addr 0x10/0xc/0x36, `detect`/`devid`,
secuencias `poweron`/`poweroff` con GPIO 219/221/222/223/225 y reguladores) y
`platformdata="ardbeg_*_pdata"`, que son justo los blobs que restaura el parche **0001**.

**Ya está commiteado en la rama del kernel** (`4d03d64aa6d`); el fichero de
`kernel/xiaomi/mocha.disabled/` es el registro reversible.
