/*
 * Shim ABI (C++ runtime) para los blobs NVIDIA de camara heredados de Android 5/6.
 *
 * camera.vendor.tegra.so y sus librerias (libbeautify.so, libFaceProc.so, ...) se
 * compilaron en 2015 contra **libstdc++** de Android L/M. En Android 12 solo existe
 * libc++: `libbeautify.so` referencia std::ios_base::Init::Init()/~Init()  (si <iostream>
 * aparece en cualquier TU) y ese simbolo VIVE en libc++.so, pero libbeautify no enlaza
 * libc++ (enlaza el libstdc++.so legacy de /system/lib, que solo tiene stubs) ->
 *   dlopen failed: cannot locate symbol "_ZNSt8ios_base4InitD1Ev"
 *
 * El arreglo es un shim vendor que SI enlaza libc++: al precargarlo con LD_PRELOAD pasa al
 * *shared group* del enlazador (bionic/linker/linker_namespaces.cpp: "This group consists of
 * the main executable, LD_PRELOAD and DF_1_GLOBAL libraries") y arrastra libc++ con el, de
 * modo que los blobs lo encuentran aunque no lo enlacen. Funciona en este dispositivo:
 * medido en vivo el 2026-10-27 (con LD_PRELOAD de libmocha_sensor_shim.so el error de
 * Singleton<SensorManager>::sLock desaparecio y subio el siguiente simbolo).
 *
 * Se referencia de verdad un simbolo de libc++ (no vale -Wl,--as-needed: el enlazador
 * descartaria la dependencia) y ademas se fuerza --no-as-needed.
 */

#include <cstdlib>
#include <ios>
#include <new>
#include <signal.h>
#include <stdexcept>

/* =========================================================================
 * MOCHA-A13 (29-11): interposicion de operator new para el Looper heredado.
 *
 * CAUSA RAIZ del pete del obturador (SIGABRT en el hilo "sensor looper t" del provider,
 * reproducible: tombstone_06 de 28-11 23:44 y tombstone_07 de 29-11 12:05, y el pid del
 * provider saltando 2215->2700 / 238->3153 justo al pulsar el boton real del obturador):
 *
 *   backtrace: abort <- libutils!android::VectorImpl::_grow+458 <- VectorImpl::push <-
 *              Looper::pollInner+836 <- Looper::pollOnce+58 <-
 *              camera.vendor.tegra.so!android::LooperThread::threadLoop+14
 *   Desmontando /system/lib/libutils.so en Thumb, el abort de _grow+458 pertenece a
 *     LOG_ALWAYS_FATAL_IF(__builtin_mul_overflow(new_capacity, mItemSize, &new_alloc_size),
 *                         "new_alloc_size overflow");
 *   (cadenas localizadas en .rodata: "__builtin_mul_overflow(new_capacity, mItemSize,
 *    &new_alloc_size)" / "new_alloc_size overflow"). Con new_capacity pequeno, lo unico que
 *   puede desbordar es mItemSize: o sea, el Vector<Response> mResponses del Looper tiene el
 *   tamano de elemento APORREADO => memoria del objeto pisada.
 *
 *   Medida en el blob (vendor/xiaomi/mocha/proprietary/lib/hw/camera.vendor.tegra.so,
 *   desmontaje Thumb; PLT en 0x17a80, stubs de 12 bytes, cabecera de 16):
 *     android::NvDeviceOrientation::NvDeviceOrientation() en 0x2851c:
 *        0x2854c  movs r0, #104              <- sizeof(android::Looper) SEGUN cabeceras 2015
 *        0x2854e  blx  <operator new>
 *        0x28556  blx  <android::Looper::Looper(bool)>   (stub .plt+0x8fc)
 *   y el LooperThread lo usa: 0x282d9 android::LooperThread::threadLoop() llama a
 *   <android::Looper::pollOnce(int,int*,int*,void**)> (stub .plt+0x8e4, en 0x282e6 =
 *   threadLoop+13, que es el +14 del backtrace) y <android::Looper::addFd...> (.plt+0x968).
 *
 *   En cambio ANDROID 13 construye su Looper mucho mas grande: desmontando
 *   /system/lib/libutils.so!android::Looper::Looper(bool) (0xfd20) los desplazamientos que
 *   escribe sobre `this` salen de add.w rX, r4, {16,20,52,72,104} y el store mas alejado esta
 *   en [rN,#132]. 104 bytes no llegan: el ctor de A13 escribe 30-60 bytes MAS ALLA del bloque
 *   que reservo el blob => corrompe el chunk vecino de heap. El fallo se manifiesta cuando
 *   llega el primer evento del sensor de orientacion: pollInner hace mResponses.push(...) y
 *   ahi el Vector ya tiene mItemSize/mCount aporreados -> overflow -> abort. Por eso la
 *   preview va bien y el obturador (que activa el sensor de orientacion) mata el provider.
 *
 * ARREGLLO: dar al blob el hueco que su sizeof de 2015 no preve. Se interpone operator new
 * SOLO para esa talla y se le anade holgado; todo lo demas sigue usando malloc igual que antes,
 * y el operator delete de libc++ es free() pelado, asi que no hay desajuste de free.
 * NO se sustituye la clase Looper: en este proceso tambien la usan libbinder/libhidl con el
 * layout de A13 (pollOnce->pollInner es una llamada directa, no interponibles), asi que
 * reimplantarla romperia el propio provider.
 * ========================================================================= */

/* sizeof(android::Looper) en las cabeceras de Android 5/6, medido en el PLT del blob. */
#define MOCHA_LEGACY_LOOPER_SIZE 104u
/* Holgado: el ctor de A13 escribe hasta [this+132]; se da margen de sobra. */
#define MOCHA_LEGACY_LOOPER_SLACK 256u

static inline void* mocha_operator_new(size_t size)
{
    if (size == MOCHA_LEGACY_LOOPER_SIZE) {
        size += MOCHA_LEGACY_LOOPER_SLACK;
    }
    void* p = malloc(size ? size : 1u);
    if (p == nullptr) {
        throw std::bad_alloc();
    }
    return p;
}

/* Nombres tal y como los importa el blob (32 bits: size_t se machala 'j'). */
extern "C" void* _Znwj(size_t size) { return mocha_operator_new(size); }
extern "C" void* _Znaj(size_t size) { return mocha_operator_new(size); }
/* Y por si algn modulo del proceso usa la variante 'm' (size_t canonica). */
extern "C" void* _Znwm(size_t size) { return mocha_operator_new(size); }
extern "C" void* _Znam(size_t size) { return mocha_operator_new(size); }


/*
 * Definiciones de la ABI GNU libstdc++ (namespace `std::` a secas, SIN `__1`) que libc++
 * NO proporciona. Medido en out/.../system/lib/libc++.so: libc++ solo exporta
 * _ZNSt3__18ios_base4Init* (std::__1::...). libbeautify.so (DT_NEEDED de
 * camera.vendor.tegra.so) declara UND _ZNSt8ios_base4InitC1Ev y _ZNSt8ios_base4InitD1Ev,
 * y solo enlaza el libstdc++.so legacy de /system/lib, que es un stub de 10 KB sin ellos.
 *
 * El unico donante completo del tree era libFaceProc.so (6923 simbolos, libstdc++ ligado
 * estaicamente). No sirve de nada: tiene DT_TEXTREL y Android 12 rechaza precargarlo
 * ('CANNOT LINK EXECUTABLE ... has text relocations'), y si se dlopen-ea desde el wrapper
 * con RTLD_GLOBAL queda en el grupo del namespace del wrapper, que el blob (cargado por
 * android_load_sphal_library) no consulta -- comprobado en vivo el 2026-10-28: libFaceProc
 * se cargo OK y libbeautify siguio sin localizar el simbolo.
 *
 * Los Init()/~Init() solo inicializan los objetos iostream globales; el blob no depende de
 * su comportamiento mas alla de enlazarlos. Los __throw_* y new/delete si se llaman, asi
 * que se implementan de verdad (rebotando a libc++).
 */
/*
 * OJO (medido 2026-10-28): definir aqui el family antiguo de operator new/delete (_Znwj,
 * _Znaj, _ZdlPv, _ZdaPv) o los lanzadores _ZSt*__throw_* PROVOCO SIGSEGV en el provider:
 * al estar en el shared group (LD_PRELOAD) el enlazador resuelve esos simbolos para TODO el
 * proceso (libutils/libbinder incluidos) y 'android::add_sysprop_change_callback' fallo en
 * 'android::VectorImpl::VectorImpl' durante call_constructors (signal 11, null deref 0x1c).
 * libc++ ya exporta _Znwj/_ZdlPv con el ABI correcto: no hay que tocarlos.
 * Solo se definen los Init de iostreams, que es lo que el loader pidio textualmente.
 */
extern "C" void _ZNSt8ios_base4InitC1Ev(void) {}
extern "C" void _ZNSt8ios_base4InitC2Ev(void) {}
extern "C" void _ZNSt8ios_base4InitD1Ev(void) {}
extern "C" void _ZNSt8ios_base4InitD2Ev(void) {}

extern "C" void mocha_cpp_shim_keepalive(void)
{
    /* Referencia real a libc++.so: std::__1::ios_base::Init::Init() y su dtor. */
    static std::ios_base::Init io_init;
    (void)io_init;
}

/* =========================================================================
 * MOCHA-A13 (2026-12-10): ignorar SIGPIPE en el provider de cámara.
 *
 * Los blobs NVIDIA (libnvmm_camera_v3 / NvOs) escriben a pipes/sockets cuyo lector
 * se cierra durante el open de la cámara. SIGPIPE tiene acción por defecto
 * "terminate", así que mata al provider: init reporta "received signal 13" y lo
 * reinicia en bucle (pid 388 -> 2396 -> 2855, medido el 2026-12-10 a t=225s y
 * t=426s, justo al abrir la cámara). En cada reinicio Cameraservice pierde el
 * dispositivo y la app de cámara ve NAME_NOT_FOUND ("Unable to retrieve camera
 * characteristics for unknown device 0: No such file or directory (-2)") y
 * crashea -> sin preview.
 *
 * Un daemon HAL debe ignorar SIGPIPE: el write() devuelve EPIPE y el proceso
 * continúa. Se hace en un constructor de este shim porque se carga por LD_PRELOAD
 * (lo más temprano del proceso provider) y la disposición de señales es por
 * proceso, por tanto cubre todos sus hilos (binder, LooperThread del blob, etc.).
 * ========================================================================= */
__attribute__((constructor))
static void mocha_cpp_shim_ignore_sigpipe(void)
{
    signal(SIGPIPE, SIG_IGN);
}
