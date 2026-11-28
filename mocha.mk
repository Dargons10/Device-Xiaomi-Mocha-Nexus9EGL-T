#
# Copyright (C) 2014 The CyanogenMod Project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

$(call inherit-product, $(SRC_TARGET_DIR)/product/languages_full.mk)
LOCAL_PATH := device/xiaomi/mocha

$(call inherit-product-if-exists, vendor/xiaomi/mocha/mocha-vendor.mk)
$(call inherit-product-if-exists, vendor/xiaomi/mocha/consolemode-blobs.mk)

# API
PRODUCT_PACKAGES += $(PRODUCT_PACKAGES_SHIPPING_API_LEVEL_29)

# Audio
# mocha (A13): fuera `audio.a2dp.default`. En 20.0 ese modulo vive dentro del modulo mainline
# de Bluetooth (packages/modules/Bluetooth/system/audio_a2dp_hw) y solo es apex_available, no
# de plataforma; kati lo rechaza con:
#   platform_availability_check.mk:37: error: Following modules are requested to be installed.
#   But are not available for platform ... audio.a2dp.default:packages/modules/Bluetooth/...
# El HAL de A2DP lo aporta el APEX com.android.btservices (ya presente), que es lo que resuelve
# el audio_policy al pedir el modulo a2dp.
PRODUCT_PACKAGES += \
    android.hardware.audio@6.0 \
    android.hardware.audio@6.0-impl \
    android.hardware.audio.effect@6.0-impl \
    android.hardware.soundtrigger@2.0-impl \
    audio.usb.default \
    audio.r_submix.default \
    audio.primary.tegra \
    libaudiohalcm \
    libaudio-resampler \
    libaudiospdif \
    libstagefrighthw \
    libtinycompress \
    tinycap_mocha \
    tinymix_mocha \
    tinyplay_mocha \
    libtinyalsa_mocha \
    tinypcminfo_mocha \
    libtinyalsa

# mocha (A13): fuera `xaplay` del listado: el unico modulo con ese nombre en el tree es
# `slesTest_xaplay` (test de frameworks/wilhelm), no el reproductor de arboles antiguos.
PRODUCT_COPY_FILES += \
    frameworks/av/services/audiopolicy/config/a2dp_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/a2dp_audio_policy_configuration.xml \
    frameworks/av/services/audiopolicy/config/audio_policy_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_volumes.xml \
    frameworks/av/services/audiopolicy/config/default_volume_tables.xml:$(TARGET_COPY_OUT_VENDOR)/etc/default_volume_tables.xml \
    frameworks/av/services/audiopolicy/config/r_submix_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/r_submix_audio_policy_configuration.xml \
    frameworks/av/services/audiopolicy/config/usb_audio_policy_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/usb_audio_policy_configuration.xml \
    $(LOCAL_PATH)/audio/audio.mocha.xml:system/vendor/etc/audio.mocha.xml \
    $(LOCAL_PATH)/audio/audio_policy_configuration.xml:system/vendor/etc/audio_policy_configuration.xml \
    $(LOCAL_PATH)/audio/nvaudio_conf.xml:system/etc/nvaudio_conf.xml \
    $(LOCAL_PATH)/audio/nvaudio_fx.xml:system/etc/nvaudio_fx.xml  \
    $(LOCAL_PATH)/audio/audio_effects.xml:system/vendor/etc/audio_effects.xml

PRODUCT_COPY_FILES += \
    frameworks/av/services/audiopolicy/enginedefault/config/example/phone/audio_policy_engine_configuration.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_configuration.xml \
    frameworks/av/services/audiopolicy/enginedefault/config/example/phone/audio_policy_engine_default_stream_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_default_stream_volumes.xml \
    frameworks/av/services/audiopolicy/enginedefault/config/example/phone/audio_policy_engine_product_strategies.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_product_strategies.xml \
    frameworks/av/services/audiopolicy/enginedefault/config/example/phone/audio_policy_engine_stream_volumes.xml:$(TARGET_COPY_OUT_VENDOR)/etc/audio_policy_engine_stream_volumes.xml

# Bluetooth
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/bluetooth/bt_vendor.conf:system/etc/bluetooth/bt_vendor.conf \
    $(LOCAL_PATH)/initfiles/bt_loader.sh:system/bin/bt_loader.sh

# MOCHA-A13: el stack de Bluetooth de A13 (packages/modules/Bluetooth/system/gd/hal/
# hci_hal_android_hidl.cc:217) pide SIEMPRE IBluetoothHci@1.1 y solo despues hace fallback a
# 1.0. Si el manifest declara solo 1.0, hwservicemanager intenta arrancar el 1.1 como HAL
# perezoso (>500 ms) y la alarma LOG_ALWAYS_FATAL de ese mismo fichero aborta com.android.bluetooth:
# "Unable to get a Bluetooth service after 500ms, start the HAL before starting Bluetooth".
# El servicio @1.1 de AOSP (hardware/interfaces/bluetooth/1.1/default) enlaza nuestro
# @1.0-impl (el de siempre, que carga libbt-vendor de Broadcom), asi que se sube solo el
# servicio y la declaracion del manifest; el vendor blob no cambia.
PRODUCT_PACKAGES += \
    android.hardware.bluetooth@1.0-impl \
    android.hardware.bluetooth@1.1-service \
    libbt-vendor

# Camera
PRODUCT_PACKAGES += \
    android.hardware.camera.provider@2.4-impl \
    android.hardware.camera.provider@2.4-service \
    camera.device@1.0-impl \
    camera.tegra \
    camera.mocha \
    libmocha_camera \
    libmocha_sensor_shim \
    libmocha_cpp_shim \
    libbeautify \
    libpowerservice_client \
    libshim_camera \
    libFaceProc

# NVIDIA camera blob configuration (the blob reads /etc/nvcamera.conf and
# /etc/model_frontal.xml = /system/etc at runtime)
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/camera/nvcamera.conf:system/etc/nvcamera.conf \
    $(LOCAL_PATH)/camera/model_frontal.xml:system/etc/model_frontal.xml

# ChargerTile
PRODUCT_PACKAGES += \
    charger \
    charger_res_images

# LED de carga
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/initfiles/charger_led.sh:system/bin/charger_led.sh

# Comm Permissions
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/handheld_core_hardware.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/handheld_core_hardware.xml \
    frameworks/native/data/etc/android.hardware.sensor.proximity.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.proximity.xml \
    frameworks/native/data/etc/android.software.sip.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.sip.xml \
    frameworks/native/data/etc/android.software.sip.voip.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.sip.voip.xml

# Configstore HAL
# mocha (A13): solo el servicio; el alias `-impl` de configstore@1.1 ya no lo aporta nadie
# en hardware/interfaces (0 coincidencias en el ninja del ultimo build valido).
PRODUCT_PACKAGES += \
    android.hardware.configstore@1.1-service

# Dexpreopt
PRODUCT_DEXPREOPT_SPEED_APPS += \
    SystemUI

# DRM HAL
PRODUCT_PACKAGES += \
    android.hardware.drm@1.0-impl \
    android.hardware.drm@1.0-service \
    android.hardware.drm@1.4-service.clearkey
   

# fastbootd
PRODUCT_PACKAGES += \
    fastbootd

# Filesystem management tools
# mocha (A13): fuera `setup_fs`. Se construia en system/extras y A13 lo elimina; el entry
# colgando hace fallar el analisis de Soong con 'module not found'. La particion cache se
# formatea con mke2fs (TARGET_USES_MKE2FS := true en BoardConfig), no se necesita setup_fs.

# FM
PRODUCT_PACKAGES += \
    FMRadio \
    libfmjni \
    libfmradio.v4l2-fm \
    brcm-uim-sysfs

# Graphics
PRODUCT_AAPT_CONFIG += xlarge large
TARGET_SCREEN_HEIGHT := 2048
TARGET_SCREEN_WIDTH := 1536
TARGET_TEGRA_VERSION := t124

PRODUCT_PACKAGES += \
    android.hardware.graphics.allocator@2.0-impl \
    android.hardware.graphics.allocator@2.0-service \
    android.hardware.graphics.composer@2.1-service \
    android.hardware.graphics.mapper@2.0-impl \
    android.hardware.renderscript@1.0-impl \
    libs \
    libshim_zw \
    libshim_atomic \
    libmocha_omx \
    libnvomxadaptor_shim \
    # mocha_glprobe  # MOCHA-A13: sonda de diagnostica, solo bajo demanda (ver init.nvgpu_shims.rc)El unico allocator con servicio/manifest de este dispositivo es @2.0 (arriba y en
# manifest.xml:67). libui prueba primero allocator 4.x y 3.x via IAllocator::getService(),
# y hwservicemanager pierde ~1 s intentando arrancarlas como HAL lazy: ~2 s por cada
# proceso que construye GraphicBufferAllocator. Ver el comentario en
# frameworks/native/libs/ui/GraphicBufferAllocator.cpp (parche local).
# Debe coincidir con la unica version de mapper instalada (mapper@2.0-impl).
PRODUCT_VENDOR_PROPERTIES += \
    ro.vendor.graphics.allocator.max_version=2

#GO
#$(call inherit-product, device/xiaomi/mocha/go_mocha.mk)


# HIDL
# mocha (A13): fuera las variantes `_system` de android.hidl.base@1.0 / manager@1.0. En 19.1
# las fabricabamos nosotros en device/xiaomi/mocha/libhidl/Android.mk; en 20.0 upstream ya las
# aporta hardware/lineage/compat (system_ext + vendor) y el modulo `..._system` no existe en
# ningun sitio -> 'module not found'. Ademas nuestro Android.mk esta renombrado a
# Android.mk.descartado-en-20.0 para no colisionar (ver libhidl/README.txt).
PRODUCT_PACKAGES += \
    android.hidl.base@1.0 \
    android.hidl.manager@1.0

# Binder
PRODUCT_PACKAGES += \
    libhidltransport \
    libhwbinder

# Healthd
PRODUCT_PACKAGES += \
    android.hardware.health@2.1-impl \
    android.hardware.health@2.1-impl.recovery \
    android.hardware.health@2.1-service

# HIDL Manifest
vintf_fragments += \
    $(LOCAL_PATH)/manifest.xml:system/vendor/manifest.xml
    
# Key layouts
PRODUCT_PACKAGES += \
    tegra-kbc.kl \
    Vendor_0955_Product_7210.kl

# Gatekeeper
PRODUCT_PACKAGES += \
    vendor.mocha.gatekeeper@1.0-service

# Keymaster
PRODUCT_PACKAGES += \
    vendor.mocha.keymaster@4.1-service

# Light
PRODUCT_PACKAGES += \
    android.hardware.light@2.0-service.mocha

# LiveDisplay
#PRODUCT_PACKAGES += vendor.lineage.livedisplay@2.0-service-nvidia

# Media config
# mocha (A13): fuera `android.hardware.media.omx@1.0-impl` (retirado upstream: ya no hay host
# OMX que implemtemtar; ver el comentario de debug.stagefright.ccodec mas abajo). El servicio
# si existe y se mantiene.
PRODUCT_PACKAGES += \
    android.hardware.media.omx@1.0-service

PRODUCT_COPY_FILES += \
    frameworks/av/media/libstagefright/data/media_codecs_google_audio.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_audio.xml \
    frameworks/av/media/libstagefright/data/media_codecs_google_video.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_google_video.xml \
    $(LOCAL_PATH)/media/media_codecs.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs.xml \
    $(LOCAL_PATH)/media/media_codecs_performance.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_codecs_performance.xml \
    $(LOCAL_PATH)/media/media_profiles_V1_0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/media_profiles_V1_0.xml

# Memtrack
PRODUCT_PACKAGES += \
    android.hardware.memtrack@1.0-service-nvidia  

# NVIDIA
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/permissions/com.nvidia.blakemanager.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/com.nvidia.blakemanager.xml \
    $(LOCAL_PATH)/permissions/com.nvidia.feature.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/com.nvidia.feature.xml \
    $(LOCAL_PATH)/permissions/com.nvidia.feature.opengl4.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/com.nvidia.feature.opengl4.xml \
    $(LOCAL_PATH)/permissions/com.nvidia.nvsi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/com.nvidia.nvsi.xml

# Codec selection.  debug.stagefright.ccodec=0 used to force the legacy OMX path (the comment here
# said "OMX(SOFTWARE)"), but Android 12 no longer builds libOmxCore/libOmxVenc/libOmxVdec (grep over
# frameworks/av/media/libstagefright/Android.bp returns nothing), so with that property set there is
# no component host at all and every video encoder creation fails.  Measured on the device:
#   MOCHA-REC: setupMediaSource err=-19  /  E/MediaRecorder: start failed: -19  (-19 = -ENODEV)
# and after setting the property to 1 the encoder probe passes and the recorder reaches the camera
# source.  CCodec (codec2) is therefore left at its default so the software codecs declared by
# media_codecs_google_video.xml are used.
# 2026-11-21: 'debug.stagefright.ccodec' se fija aqui en 4, NO en 1.  Leido el codigo en
# frameworks/av/media/codec2/sfplugin/Codec2InfoBuilder.cpp:302-327: la propiedad admite 0..4 y el
# valor que realmente se usa cuando la propiedad NO esta puesta es 4 ('All components are available
# with their normal ranks'), mientras que 1 coloca primero los 'c2.android.' de audio y empuja al
# FINAL de la clasificacion todos los '.avc.decoder' y '.avc.encoder'.  Medido en la tableta con la
# grabacion funcionando: 'getprop debug.stagefright.ccodec' esta VACIO (o sea, opcion 4) y aun asi
# el clip salio h264 Constrained Baseline 1280x720 + aac LC 48 kHz estereo con moov valido
# (VID_20261121_091725.mp4, 6630715 B, 8,48 s).  Lo que de verdad arreglo la grabacion fue el
# media_codecs.xml limpio (fueras las entradas muertas de OMX.Nvidia; md5 instalado 540becf4210f =
# el que produce la compilacion), no esta propiedad.  Se pone 4 de forma explicita para reproducir
# la configuracion verificada y para que un cambio de defecto aguas arriba no nos mueva a 1.
# Ademas 'find out/target/product/mocha -name libOmxCore.so' devuelve 0: en Android 12 no existe el
# host OMX, asi que cualquier valor que dependa de OMX queda descartado.
PRODUCT_PROPERTY_OVERRIDES += \
    debug.stagefright.ccodec=4 \
    debug.stagefright.c2-poolmask=0x50000

# Overlay
DEVICE_PACKAGE_OVERLAYS += \
    $(LOCAL_PATH)/overlay
        
# Permissions
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.audio.low_latency.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.audio.low_latency.xml \
    frameworks/native/data/etc/android.hardware.audio.output.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.audio.output.xml \
    frameworks/native/data/etc/android.hardware.audio.pro.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.audio.pro.xml \
    frameworks/native/data/etc/android.hardware.bluetooth.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.bluetooth.xml \
    frameworks/native/data/etc/android.hardware.bluetooth_le.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.bluetooth_le.xml \
    frameworks/native/data/etc/android.hardware.camera.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.xml \
    frameworks/native/data/etc/android.hardware.camera.autofocus.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.autofocus.xml \
    frameworks/native/data/etc/android.hardware.camera.manual_postprocessing.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.manual_postprocessing.xml \
    frameworks/native/data/etc/android.hardware.camera.manual_sensor.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.manual_sensor.xml \
    frameworks/native/data/etc/android.hardware.camera.front.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.front.xml \
    frameworks/native/data/etc/android.hardware.camera.full.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.full.xml \
    frameworks/native/data/etc/android.hardware.camera.raw.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.camera.raw.xml \
    frameworks/native/data/etc/android.hardware.ethernet.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.ethernet.xml \
    frameworks/native/data/etc/android.hardware.faketouch.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.faketouch.xml \
    frameworks/native/data/etc/android.hardware.location.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.location.xml \
    frameworks/native/data/etc/android.hardware.location.gps.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.location.gps.xml \
    frameworks/native/data/etc/android.hardware.opengles.aep.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.opengles.aep.xml \
    frameworks/native/data/etc/android.hardware.vulkan.compute-0.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.compute-0.xml \
    frameworks/native/data/etc/android.hardware.vulkan.level-1.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.level.xml \
    frameworks/native/data/etc/android.hardware.vulkan.version-1_0_3.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.vulkan.version.xml \
    frameworks/native/data/etc/android.hardware.sensor.accelerometer.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.accelerometer.xml \
    frameworks/native/data/etc/android.hardware.sensor.compass.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.compass.xml \
    frameworks/native/data/etc/android.hardware.sensor.gyroscope.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.gyroscope.xml \
    frameworks/native/data/etc/android.hardware.sensor.light.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.light.xml \
    frameworks/native/data/etc/android.hardware.sensor.proximity.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.proximity.xml \
    frameworks/native/data/etc/android.hardware.touchscreen.multitouch.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.touchscreen.multitouch.xml \
    frameworks/native/data/etc/android.hardware.touchscreen.multitouch.distinct.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.touchscreen.multitouch.distinct.xml \
    frameworks/native/data/etc/android.hardware.touchscreen.multitouch.jazzhand.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.touchscreen.multitouch.jazzhand.xml \
    frameworks/native/data/etc/android.hardware.usb.accessory.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.accessory.xml \
    frameworks/native/data/etc/android.hardware.usb.host.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.usb.host.xml \
    frameworks/native/data/etc/android.hardware.wifi.direct.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.direct.xml \
    frameworks/native/data/etc/android.hardware.wifi.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.wifi.xml \
    frameworks/native/data/etc/handheld_core_hardware.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/handheld_core_hardware.xml \
    frameworks/native/data/etc/tablet_core_hardware.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/tablet_core_hardware.xml \
    frameworks/native/data/etc/android.hardware.sensor.stepcounter.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.stepcounter.xml \
    frameworks/native/data/etc/android.hardware.sensor.stepdetector.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.stepdetector.xml \
    frameworks/native/data/etc/android.software.freeform_window_management.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.freeform_window_management.xml\
    frameworks/native/data/etc/android.hardware.sensor.stepcounter.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.stepcounter.xml \
    frameworks/native/data/etc/android.hardware.sensor.stepdetector.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.hardware.sensor.stepdetector.xml \
    frameworks/native/data/etc/android.software.app_widgets.xml:$(TARGET_COPY_OUT_VENDOR)/etc/permissions/android.software.app_widgets.xml

PRODUCT_CHARACTERISTICS := tablet

# PHS
# mocha (A13): el modulo de device/xiaomi/mocha/nvphs/Android.mk se llama `nvphsd.conf`
# (LOCAL_MODULE) y su SRC es nvphsd.tn8.conf; el nombre `nvphsd.tn8.conf` no es un modulo.
PRODUCT_PACKAGES += \
    nvphsd.conf

# Power
# mocha (A13): fuera `power.tegra`: no existe ese modulo en el tree (el HAL de energia de este
# device es el nuestro, android.hardware.power@1.0-service.mocha en hidl/power, que enlaza
# vendor.lineage.power@1.0 aportado por patches/hardware/lineage/interfaces).
PRODUCT_PACKAGES += \
    android.hardware.power@1.0-service.mocha

# Ship libprotobuf-cpp-lite-v29.so for fix _ZN6google8protobuf8internal13empty_string_E
PRODUCT_COPY_FILES += \
    prebuilts/vndk/v29/arm/arch-arm-armv7-a-neon/shared/vndk-core/libprotobuf-cpp-lite.so:$(TARGET_COPY_OUT_VENDOR)/lib/libprotobuf-cpp-lite-v29.so \

# Product
PRODUCT_CHARACTERISTICS := tablet

# Ramdisk
# mocha (A13): fuera `init.ussrd.rc`, `ussrd.conf` y `ussr_setup`: el bloque de
# initfiles/Android.mk que construia init.ussrd.rc esta comentado y no hay modulos para
# ussrd.conf/ussr_setup en todo el arbol (0 coincidencias en Android.bp/Android.mk).
# Los blobs /system/etc/ussrd.conf del volcado stock siguen instalandose por PRODUCT_COPY_FILES
# en vendor/xiaomi/mocha/mocha-vendor.mk; lo que no existe es el daemon ni su rc.
PRODUCT_PACKAGES += \
    fstab.tn8 \
    init.cal.rc \
    init.comms.rc \
    init.hdcp.rc \
    init.t124.rc \
    init.tegra.rc \
    init.tlk.rc \
    init.tn8.rc \
    init.tn8.usb.rc \
    init.tn8_common.rc \
    power.tn8.rc \
    power.mocha.rc \
    ueventd.tn8.rc \
    init.nvgpu_shims.rc

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/initfiles/init.renderer.sh:$(TARGET_COPY_OUT_VENDOR)/bin/init.renderer.sh

# Sensors
PRODUCT_PACKAGES += \
    android.hardware.sensors@1.0-impl \
    android.hardware.sensors@1.0-service \
    sensors.tegra

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/sensors/_hals.conf:$(TARGET_COPY_OUT_VENDOR)/etc/sensors/_hals.conf

# Soong namespaces
PRODUCT_SOONG_NAMESPACES += device/xiaomi/mocha

# System properties
-include $(LOCAL_PATH)/system_prop.mk

# Thermal
PRODUCT_PACKAGES += \
    android.hardware.thermal@1.0-impl \
    android.hardware.thermal@1.0-service \
    thermalhal.tn8.xml

# TimeKeep
# mocha (A13): fuera `timekeep` y `TimeKeep`. A13 elimina system/extras/timekeep (no hay
# modulo en todo el arbol). El reloj del kernel sigue sincronizandose por el propio driver
# tegra; si algun dia hace falta, habria que traerlo como modulo propio en el DT.

# Trust HAL
PRODUCT_PACKAGES += \
    vendor.lineage.trust@1.0-service

# Touch
PRODUCT_PACKAGES += \
    vendor.lineage.touch@1.0-service.mocha

# USB HAL
PRODUCT_PACKAGES += \
    android.hardware.usb@1.0-service.basic

# ==== MOCHA-A13: nota sobre adb por USB ==============================
# El adbd de A12/A13 (packages/modules/adb/daemon/usb.cpp) SOLO sabe hablar con el
# gadget por AIO (io_submit sobre /dev/usb-ffs/adb/ep{0,1,2}). El f_fs de este kernel
# 3.10 (drivers/usb/gadget/f_fs.c: ffs_epfile_operations) no define .aio_read/.aio_write,
# solo .read/.write -> io_submit devuelve EINVAL y adbd cierra el transporte
# ("UsbFfs: connection terminated: failed to submit read: Invalid argument"); el host
# enumerate el gadget pero ve el equipo como "offline" (por eso el adb de TWRP, que usa
# lecturas sincronas, si funciona).
# La propiedad ro.adb.nonblocking_ffs del A9/A10 ya NO existe en A13, asi que se quito.
# Opciones pendientes para adb por USB:
#   1) retropalpar al kernel el soporte AIO de f_fs (es lo que hicieron los puertos de
#      dispositivos legacy: ffs_epfile_io(struct file*, struct ffs_io_data*) + is_aio), o
#   2) parchear adbd para usar read/write sincronos en el endpoint.
# Mientras tanto se habilita adb por TCP en init.tn8.rc (no pasa por f_fs).
# =====================================================================

# Vibrator
PRODUCT_PACKAGES += \
    android.hardware.vibrator@1.0-service.mocha

# Vendor seccomp policy files for media components:
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/seccomp/mediacodec.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediacodec.policy

# Widevine DRM
# mocha (A13): fuera `libprotobuf_shim`: no hay ningun modulo con ese nombre en el arbol.
# El shim de protobuf que necesita el stack Widevine stock se resuelve instalando la variant
# v29 de libprotobuf-cpp-lite (ver el PRODUCT_COPY_FILES de prebuilts/vndk/v29 mas arriba).

PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/seccomp/mediacodec.policy:$(TARGET_COPY_OUT_VENDOR)/etc/seccomp_policy/mediacodec.policy

# Wifi
PRODUCT_COPY_FILES += \
    $(LOCAL_PATH)/wifi/dhcpcd.conf:$(TARGET_COPY_OUT_VENDOR)/etc/dhcpcd/dhcpcd.conf

# Wifi (All Shield devices xurrently use broadcom wifi / bluetooth modules)
    $(call inherit-product-if-exists, hardware/broadcom/wlan/bcmdhd/config/config-bcm.mk)
    $(call inherit-product-if-exists, hardware/broadcom/wlan/bcmdhd/firmware/bcm4354/device-bcm.mk)

PRODUCT_PACKAGES += \
    android.hardware.wifi@1.0-service \
    hostapd \
    conn_init \
    wpa_supplicant \
    wpa_supplicant.conf


# Camera app
PRODUCT_PACKAGES += \
    Camera2

# Vendor security patch level

PRODUCT_PROPERTY_OVERRIDES += \
    ro.lineage.build.vendor_security_patch=2018-01-05 \
    ro.vendor.build.security_patch=2018-01-05

# Puerta de registro (T-02): un brunch de mocha no arranca si el registro de parches no
# reproduce el arbol.  Ver patches/README.md y patches/check.sh.
include $(LOCAL_PATH)/patches/registry_gate.mk

# ==== MOCHA-A13 (cuarentena de camara para estabilizar el arranque) =========
# El provider de camara revienta con SIGSEGV nada mas arrancar y entra en crash-loop
# cada 2 s (arrastra a cameraserver/system_server y machaca tombstoned). Para validar el
# resto del arranque se saca el frente de camara del producto Y de la entrada VINTF de
# manifest.xml (declarar una instancia sin binario hace fallar el chequeo de
# compatibilidad VINTF de A13). Los modulos tampoco se definen: ver camera/Android.mk,
# puerta con MOCHA_CAMERA_OFF.
# Reactivar: MOCHA_CAMERA_OFF := false y descomentar el bloque <hal> en manifest.xml.
MOCHA_CAMERA_OFF := false
ifeq ($(MOCHA_CAMERA_OFF),true)
PRODUCT_PACKAGES := $(filter-out \
    android.hardware.camera.provider@2.4-service \
    android.hardware.camera.provider@2.4-impl \
    camera.device@1.0-impl \
    camera.tegra \
    camera.mocha \
    libbeautify \
    libmocha_cpp_shim \
, $(PRODUCT_PACKAGES))
endif
# ============================================================================
