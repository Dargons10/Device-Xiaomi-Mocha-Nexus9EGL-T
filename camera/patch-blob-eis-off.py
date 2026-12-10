#!/usr/bin/env python3
"""
[mocha] Parche binario de camera.vendor.tegra.so: desactiva el listener de
orientación (EIS) del blob NVIDIA.

Contexto (2026-12-09):
  En Android 13 la llamada binder ISensorServer.createSensorEventConnection del
  provider de cámara devuelve BR_FAILED_REPLY (29201) aunque getSensorList
  (misma interfaz) funciona. libsensor.so A13 devuelve queue NULL ->
  NvDeviceOrientation::initialize aborta -> NvCameraHal3Core::open falla ->
  ~NvDeviceOrientation::disable() desreferencia la queue NULL -> SIGSEGV en
  bucle (el provider de cámara muere y la cámara no abre).

  El shim libmocha_sensor_shim.so ya interpone createEventQueue(devolviendo una
  queue dummy) y los métodos no-virtuales peligrosos, PERO el blob asigna la
  queue a un sp<SensorEventQueue>: el incStrong dispara onFirstRef(), que
  desreferencia mSensorEventConnection (nulo) -> SIGSEGV distinto.

  Este parche neutraliza las dos funciones del blob que tocan la queue:
    - android::NvDeviceOrientation::initialize() (vaddr 0x28720):
        antes:  push {r0-r6,lr} ... (todo el init del listener)
        ahora:  movs r0, #1 ; bx lr        (devuelve "éxito", listener inerte)
      => NvCameraHal3Core::open continúa y la cámara abre.
    - android::NvDeviceOrientation::disable() (vaddr 0x285d4):
        antes:  push {r4,r5,lr} ... (disableSensor sobre la queue)
        ahora:  bx lr                 (no-op; evita disable(NULL))

  Coste: se pierde la estabilización por giroscopio (EIS) y la lectura de
  orientación del sensor interno. La captura (preview + foto + vídeo) funciona.

  Verificado con llvm-objdump --mattr=+thumb-mode sobre el blob
  BuildId a697ffe6eda299a75fb7ba80e0c54fd2f60dea13 (R21.8 vendor de mocha).
  En este ELF el offset de fichero == vaddr en el segmento de código LOAD
  0x000000 (R E). El script verifica los bytes originales antes de parchear
  (idempotente: si ya está parcheado, no hace nada).

Uso: patch-blob-eis-off.py <camera.vendor.tegra.so>
"""
import sys

# (nombre, vaddr, bytes_originales, bytes_parcheados)
PATCHES = [
    # initialize(): push {r0,r1,r2,r3,r4,r5,r6,lr} -> movs r0,#1 ; bx lr ; nop ; nop
    ("NvDeviceOrientation::initialize", 0x28720,
     bytes.fromhex("7f b5 04 46 35 49 02 a8".replace(" ", "")),
     bytes.fromhex("01 20 70 47 00 bf 00 bf".replace(" ", ""))),
    # disable(): push {r4,r5,lr} -> bx lr ; nop ; nop
    ("NvDeviceOrientation::disable", 0x285d4,
     bytes.fromhex("37 b5 04 46 0c 49".replace(" ", "")),
     bytes.fromhex("70 47 00 bf 00 bf".replace(" ", ""))),
]


def main():
    if len(sys.argv) != 2:
        print(f"uso: {sys.argv[0]} <blob.so>", file=sys.stderr)
        return 2
    path = sys.argv[1]
    with open(path, "rb") as f:
        data = bytearray(f.read())

    changed = 0
    for name, va, orig, patched in PATCHES:
        cur = bytes(data[va:va + len(orig)])
        if cur == orig:
            data[va:va + len(patched)] = patched
            changed += 1
            print(f"[mocha-eis-off] parcheado {name} @ {hex(va)}")
        elif bytes(data[va:va + len(patched)]) == patched:
            print(f"[mocha-eis-off] {name} ya estaba parcheado, ok")
        else:
            print(f"[mocha-eis-off] ERROR: {name} @ {hex(va)} no coincide: "
                  f"{cur.hex(' ')} (esperado {orig.hex(' ')}) — blob distinto?",
                  file=sys.stderr)
            return 1

    if changed:
        with open(path, "wb") as f:
            f.write(data)
        print(f"[mocha-eis-off] {changed} parch(es) aplicados a {path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
