# K-72 — Fuga del descriptor del sensor de la cámara

**Estado:** root cause arreglado (commit `23a891a`, 2026-10-12… véase §8).
**Ficheros:** `device/xiaomi/mocha/camera/Camera3Wrapper.cpp`
(`sweepSensorFdsEnabled`, `sensorDeviceForName`, `preSweepSensorFor`,
`closeLeakedSensorFds`).
**Medición original:** 2026-11-20, en el dispositivo (mocha / Tegra K1).

El blob de cámara de NVIDIA (2015) **filtra el descriptor (fd) del nodo del
sensor** cuando una apertura falla. Mientras ese fd siga vivo, el nodo del
sensor queda ocupado y **toda apertura posterior de la cámara falla con
`-EBUSY`**, de forma permanente hasta que el proceso provider muere (el kernel
cierra sus fds al terminar el proceso).

---

## 1. Resumen

- **Bug:** el blob abre el nodo del sensor (`/dev/imx179` cámara trasera,
  `/dev/ov5693` frontal) y, si `getStaticCharacteristics()` falla, **no cierra
  el fd**. El fd queda colgando en el proceso provider.
- **Consecuencia:** el nodo del sensor aparece tomado; cualquier `open()`
  posterior devuelve `Device or resource busy` y la cámara deja de enumerar/abrir.
- **Fix de raiz:** un "barrido" (`sweep`) que cierra los fds de sensor filtrados
  antes de abrir, **restringido al sensor de la cámara que se está abriendo**
  (§7), y **encendido por defecto** (§8).

## 2. Síntoma

Con un fd de sensor filtrado, las aperturas siguientes fallan en cadena:

```
OV5693 ****  Can not open camera device: Device or resource busy
ERROR: Failed to power on the sensor.
NvPclDriverInitializeDataNvOdmSensor: NvOdm driver did not provide sensor FuseID
NvCameraHal3Core: getStaticInfo-- error [0x8]
CamDev@3.2-impl: open: cannot open camera 0!
```

y la cámara afectada **desaparece de la enumeración** (`ready with 1 camera
devices` en vez de 2). La app muere en `Camera2OneCameraOpenerImpl.open:118`.

## 3. Medición directa en el dispositivo (2026-11-20)

Provider vivo (pid 5945) **sin ninguna sesión de cámara activa**, y aun así:

```
lrwx------ 1 cameraserver audio 64 13 -> /dev/ov5693
```

El fd 13 apunta al sensor frontal y sigue abierto sin sesión alguna. Enquanto
viva, el nodo está tomado. Al **matar el provider** (el kernel cierra sus fds al
morir el proceso) la apertura siguiente sí funciona:

```
ardbeg_imx179_power_on finished
ardbeg_ov5693_power_on finished
ready with 2 camera devices
```

Esto confirma que el bloqueo es **un fd colgando del proceso**, no un estado de
hardware irrecuperable.

## 4. Causa raíz

El blob de 2015 abre el dispositivo del sensor y, en la ruta de error de
`getStaticCharacteristics()`, **no hace `close()`** del descriptor. El fd queda
colgando en el proceso provider (que es de larga vida). Como el driver del sensor
cuenta referencias, el nodo queda "busy" para cualquier `open()` posterior.

## 5. Qué NO se puede cerrar

El barrido **solo** cierra descriptores que apuntan a un **nodo de sensor**. Los
nodos de **canal** del pipeline de video **no se tocan**:

- `/dev/nvhost-vi*` (Video Input)
- `/dev/nvhost-isp*` (Image Signal Processor)
- `/dev/camera.pcl`
- `/dev/nvmap`

Cerrar uno de esos con una sesión viva rompería el pipeline VI/ISP. Por eso cada
descriptor se comprueba con `readlink()` sobre `/proc/self/fd/N` y solo se cierra
si el destino es exactamente el nodo de sensor esperado. Si `/proc` no está
disponible, el barrido no se ejecuta (fail-safe).

## 6. El barrido: dos puntos de entrada

- **`preSweepSensorFor(name)`** — preventivo: se llama **antes** de abrir. Si el
  nodo del sensor que hace falta para esa cámara ya está tomado por un fd del
  mismo proceso, lo cierra antes de abrir (evita el `-EBUSY`).
- **`closeLeakedSensorFds(motivo, sensor)`** — en la **ruta de error** del blob:
  tras un fallo de apertura, cierra el fd de sensor filtrado para que el
  reintento siguiente no arranquem ya con el nodo busy.

El sensor objetivo se deduce del id de cámara con `sensorDeviceForName()`,
según `nvcamera.conf` (líneas 24-25 del tree):

```
camera0=/dev/imx179,back,0,mono
camera1=/dev/ov5693,front,270,mono
```

La comprobación posterior es **literal** (`strcmp(destino, sensor)`), así que una
confusión de id nunca puede cerrar el sensor equivocado.

## 7. Por qué el barrido solo toca el sensor de la cámara que se abre

**Medición 2026-11-20 con un barrido general** (cerrar *cualquier* fd de sensor):
los fallos de apertura **crecían ciclo a ciclo** (fallos 1, 2, 3, 4 y `Can not
open camera device` 0, 3, 6, 9). Cerrar un nodo de sensor **ajeno** a la cámara
que se está abriendo **apaga el sensor de una sesión viva**
(`ov5693_release` → `ov5693_pm_wr(NVC_PWR_OFF)`), o sea **empeora** el estado en
lugar de arreglarlo.

Por eso el barrido **solo puede cerrar el nodo del sensor que corresponde al id
que estamos intentando abrir**; si el id no se reconoce, **no se cierra nada**.
Esta restricción es la que hace que el barrido sea seguro de dejar siempre
encendido (§8).

## 8. El fix de raíz (commit `23a891a`, 2026-12-10)

El barrido ya es seguro (§7), pero **vivía detrás de un knob** que en la
práctica estaba siempre apagado:

- `sweepSensorFdsEnabled()` solo devolvía `true` si existía
  `MOCHA_SWEEP_SENSOR_FDS` o el fichero `/data/local/tmp/mocha-sweep-sensor-fds`.
- **Ambas vías estaban muertas en operación normal:**
  1. `/data/local/tmp` es **tmpfs** y se limpia en cada reboot → el fichero knob
     nunca sobrevive a un arranque.
  2. aunque existiera, el HAL corre como `hal_camera_default` y SELinux le niega
     `{ search }` sobre el directorio etiquetado `shell_data_file`
     (`avc: denied { search } … tcontext=u:object_r:shell_data_file:s0`), así que
     el `fopen()` fallaba igualmente.

Resultado: el barrido estaba **siempre OFF**, y un fd de sensor filtrado por una
sesión abortada dejaba el nodo **BUSY de forma permanente**: el `open()` del blob
fallaba con `-EBUSY`, cameraserver lo propagaba como `-EINVAL`
(`connectHelper:1946 'Illegal argument to HAL module'`) y la app moría en
`Camera2OneCameraOpenerImpl.open:118`.

**Cambio:** el barrido queda **ENCENDIDO por defecto** (`if (!f) return true;`).
El knob sigue permitiendo apagarlo para depurar: escribir `0` en
`/data/local/tmp/mocha-sweep-sensor-fds` o `MOCHA_SWEEP_SENSOR_FDS=0`.

> Nota: el denial `hal_camera_default → shell_data_file search` que citaba el
> punto 2 de esta sección se arregló el 2026-12-12 (commit `83583fa`) dando
> permiso de lectura a los knobs de `/data/local/tmp`. Con eso, el knob del
> barrido también sería utilizable de nuevo si alguien quiere apagarlo sin
> recompilar.

## 9. Verificación y notas

- Con el fd de sensor filtrado (reproducible matando/abortando una sesión), el
  barrido preventivo cierra el fd antes de abrir y la cámara vuelve a enumerar
  (`ready with 2 camera devices`).
- El barrido **no** toca los nodos de canal (§5), así que no interfiere con una
  sesión VI/ISP viva.
- Relacionado: el detector **K-97** de `nvhost_submit_shim` cubre el atasco de
  vídeo (flood de `syncpt semaphore failed`); K-72 cubre la fuga del fd de
  sensor. Son mecanismos distintos y complementarios.