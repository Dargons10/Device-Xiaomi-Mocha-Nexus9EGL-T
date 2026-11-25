libhidl/ — descartado en LineageOS 20.0 (A13)

En 19.1 este Android.mk fabricaba cuatro modulos falsos sobre libhidltransport:
    android.hidl.base@1.0            (vendor)
    android.hidl.manager@1.0         (vendor)
    android.hidl.base@1.0_system     (/system/lib/android.hidl.base@1.0.so)
    android.hidl.manager@1.0_system  (/system/lib/android.hidl.manager@1.0.so)
Eran necesarios porque aquel arbol no instalaba esas sonames en el lado sistema.

En 20.0 upstream ya las aporta hardware/lineage/compat/Android.bp (cc_library_shared con
system_ext_specific: true y vendor_available: true). Mantener los nuestros rompia kati:

  build/make/core/base_rules.mk:338: error: device/xiaomi/mocha/libhidl:
    MODULE.TARGET.SHARED_LIBRARIES.android.hidl.base@1.0 already defined by hardware/lineage/compat.

Por eso el fichero se renombrro a Android.mk.descartado-en-20.0: el include del DT es
'all-makefiles-under', asi que solo recoge ficheros llamados exactamente Android.mk.
Y en mocha.mk se quitaron las dos entradas _system de PRODUCT_PACKAGES (ese modulo ya
no existe, darfa "module not found").

Si alguna vez volviera a hacer falta (p.ej. un blob que pida la soname en /system/lib),
restaurar el nombre del fichero y volver a comprobar colisiones con hardware/lineage/compat.
