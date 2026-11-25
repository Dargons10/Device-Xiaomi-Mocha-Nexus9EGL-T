/*
 * a13_rec v5 - caja negra de arranque para mocha / LineageOS 20.0 (A13)
 *
 * Por que existe: el tablet no tiene consola de nucleo (sin CONFIG_LOGO ni
 * FRAMEBUFFER_CONSOLE), y el arranque A13 muere tan pronto que no escribe nada
 * en /data, asi que no hay logcat ni adbd de donde sacar el motivo.  Esta pieza
 * entra en el ramdisk como /init, o sea corre como pid 1 ANTES que el init real.
 *
 * Causa raiz de que la v1..v4 no dejaran NI UN fichero (MEDIDO, no suposicion):
 * el ramdisk trae /dev VACIO (0 entradas, comprobado dentro del boot.img) y
 * quien monta tmpfs+devtmpfs en /dev, proc en /proc y sysfs en /sys es el FIRST
 * STAGE de Android (first_stage_init.cpp:236-255, todos con CHECKCALL).  Como
 * esta caja SUSTITUYE a ese first stage, se quedaba sin /dev: no existia
 * /dev/kmsg ni /dev/block/mmcblk0p28, asi que fallaba la marca, fallaba la monta
 * de CAC y fallaba la escritura de misc.  De ahi "cero senales".
 *
 * Arreglo (v5): montar devtmpfs, proc y sysfs/pstore en un punto PROPIO, /caja,
 * y usar siempre esas rutas espejo.  No se toca /dev, /proc ni /sys reales a
 * proposito: el first stage monta esos puntos con CHECKCALL, y un EBUSY
 * nuestro lo mataria (panic de kernel = otra muerte silenciosa).
 *
 * Orden: 0) espejo /caja; 1) marca en kmsg; 2) hijo que cada PASO s monta CAC
 * (bloques del espejo), escribe marca+contador, cosecha el pstore del arranque
 * ANTERIOR y vuelca el anillo del kernel; 3) al cerrar la ventana, estado
 * (montajes y procesos vivos desde el proc espejo) y decision: corte 1 reinicio
 * en caliente, corte 2 marca boot-recovery en misc + reinicio, tope HALT;
 * 4) el padre hace execv("/real_init") conservando pid 1.
 *
 * Otras lecciones medidas que siguen dentro:
 *   - las rutas by-name (CAC/MSC) las crea ueventd, y en un arranque muerto
 *     pronto no existen: la v1 buscaba solo by-name y no escribio nada;
 *   - mount(2) NO entiende fstype "auto": hay que probar ext4/ext2/vfat/f2fs;
 *   - no tocamos /data (UDA).
 */

#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/klog.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#define ANILLO      (3u * 1024u * 1024u)  /* copia del anillo del nucleo */
#define PASO        6                     /* segundos entre intentos */
#define HASTA       150                   /* ventana de captura por arranque */
#define MONTACAC    "/mnt_cac"
#define ESPEJO      "/caja"               /* devtmpfs/proc/sys en punto propio */
#define E_DEV       ESPEJO "/dev"
#define E_PROC      ESPEJO "/proc"
#define E_SYS       ESPEJO "/sys"
#define E_PSTORE    E_SYS "/fs/pstore"
#define ARRANQUE    MONTACAC "/a13_arranque.txt"
#define CONTADOR    MONTACAC "/a13_rec_contador"
#define CICLOS_MAX  3                     /* arranques diagnosticos en cadena */
#define TOPE_PSTORE (2u * 1024u * 1024u)

/* by-name las crea ueventd (segunda etapa); las rutas crudascias las pone
 * devtmpfs al sonda el controlador MMC, asi que estan disponibles mucho antes.
 * PRIMERO se usan las del espejo /caja, porque en un arranque muerto pronto el
 * /dev de verdad nunca llega a montarse (lo monta el first stage). */
static const char *cac_paths[] = {
    E_DEV "/block/mmcblk0p28",                    /* CAC = /cache */
    "/dev/block/mmcblk0p28",
    "/dev/block/platform/sdhci-tegra.3/by-name/CAC",
    "/dev/block/by-name/CAC",
    NULL,
};

static const char *misc_paths[] = {
    E_DEV "/block/mmcblk0p10",                    /* MSC = misc */
    "/dev/block/mmcblk0p10",
    "/dev/block/platform/sdhci-tegra.3/by-name/MSC",
    "/dev/block/by-name/MSC",
    NULL,
};

static char *anillo;
static size_t anillo_n;
static int t_actual;
static int ciclos;      /* numero de este corte de arranque, 1 en el primero */
static int disco_ok;    /* CAC se pudo montar en alguna ocasion */
static char base[256] = MONTACAC;  /* punto de escritura efectivo de CAC */

/* Tipos de sistema de ficheros a intentar.  MEDIDO: pasar "auto" al mount(2)
 * del kernel NO funciona (el autoprobing lo hace mount(8) en userspace probando
 * tipos uno a uno), y ese era el motivo real de que la v1 no escribiera nada en
 * CAC, no solo lo de by-name.  CAC esta en ext2 y el kernel la monta con el
 * driver ext4 cuando toca, asi que se prueban los dos explicitamente. */
static const char *tipos_fs[] = { "ext4", "ext2", "vfat", "f2fs", NULL };

static int nodo_bloque(const char *nombre, const char *destino);

/* iCAC ya esta montada por otro (el init real, o TWRP en una prueba manual)?
 * ext4/ext2 no permiten montar la MISMA particion en lectura/escritura dos
 * veces, asi que insistir falla; lo correcto es escribir en el punto que ya
 * existe.  Se consulta el proc del espejo, no /proc real. */
static int punto_montado(char *salida, size_t n) {
    FILE *m = fopen(E_PROC "/mounts", "r");
    char linea[512];
    if (!m) return 0;
    while (fgets(linea, sizeof(linea), m)) {
        char dev[256], pto[256];
        if (!strstr(linea, "mmcblk0p28")) continue;
        if (sscanf(linea, "%255s %255s", dev, pto) == 2) {
            snprintf(salida, n, "%s", pto);
            fclose(m);
            return 1;
        }
    }
    fclose(m);
    return 0;
}

static int con_cache(int (*cuerpo)(void)) {
    char punto[256];

    if (punto_montado(punto, sizeof(punto))) {
        snprintf(base, sizeof(base), "%s", punto);
        disco_ok = 1;
        if (cuerpo) cuerpo();
        sync();
        return 0;
    }

    nodo_bloque("mmcblk0p28", E_DEV "/block/mmcblk0p28");

    snprintf(base, sizeof(base), "%s", MONTACAC);
    mkdir(MONTACAC, 0755);
    for (const char **d = cac_paths; *d; d++) {
        if (access(*d, R_OK) != 0) continue;
        for (const char **t = tipos_fs; *t; t++) {
            if (mount(*d, MONTACAC, *t, MS_RELATIME, NULL) != 0) continue;
            disco_ok = 1;
            if (cuerpo) cuerpo();
            sync();
            umount(MONTACAC);
            return 0;
        }
    }
    return -1;
}

/* Espejo de los sistemas de ficheros virtuales.  Cada mount va a un punto bajo
 * /caja, NUNCA a /dev, /proc o /sys: el first stage de A13 los monta con
 * CHECKCALL y un EBUSY nuestro lo mataria.  Devolvemos quejas por kmsg para
 * que queden en la consola del arranque siguiente. */
static void abrir_espejo(void) {
    mkdir(ESPEJO, 0755);
    mkdir(E_DEV, 0755);
    mkdir(E_DEV "/block", 0755);
    /* Intento de devtmpfs: en NUESTRO kernel (R21.8, A12 y A13 por igual) esta
     * CONFIG_DEVTMPFS sin definir, asi que esto da ENODEV y es lo esperado.
     * Los nodos se crean a mano con nodo_bloque() a partir de sysfs. */
    if (mount("devtmpfs", E_DEV, "devtmpfs", MS_NOEXEC | MS_NOSUID, NULL) != 0)
        dprintf(2, "a13_rec: devtmpfs no disponible (%s): se crean los nodos a mano\n",
                strerror(errno));
    mkdir(E_PROC, 0755);
    if (mount("proc", E_PROC, "proc", MS_NOSUID | MS_NOEXEC | MS_NODEV, NULL) != 0)
        dprintf(2, "a13_rec: espejo proc en %s fallo: %s\n", E_PROC, strerror(errno));
    mkdir(E_SYS, 0755);
    if (mount("sysfs", E_SYS, "sysfs", MS_NOSUID | MS_NOEXEC | MS_NODEV, NULL) != 0)
        dprintf(2, "a13_rec: espejo sysfs en %s fallo: %s\n", E_SYS, strerror(errno));
    /* /sys/fs/pstore lo crea el propio kernel al registrar pstore; no hace
     * mkdir (sysfs no lo permite). */
    if (mount("pstore", E_PSTORE, "pstore", MS_NOSUID | MS_NOEXEC, NULL) != 0)
        dprintf(2, "a13_rec: pstore en %s fallo: %s\n", E_PSTORE, strerror(errno));
}

/* MEDIDO: # CONFIG_DEVTMPFS is not set en los dos .config.  El /dev de Android
 * es un tmpfs vacio y quien crea los nodos es ueventd, un servicio que init
 * arranca en segunda etapa.  En un arranque que muere antes, no existe NI UN
 * nodo de bloque: por eso la caja se fabrica el nodo con el mayor:menor que
 * sysfs publica en /block/<dispositivo>/dev. */
static int nodo_bloque(const char *nombre, const char *destino) {
    char ruta[256], buf[32];
    int in, n, maj, men;

    if (access(destino, R_OK) == 0) return 0;

    snprintf(ruta, sizeof(ruta), E_SYS "/block/%s/dev", nombre);
    in = open(ruta, O_RDONLY);
    if (in < 0) {
        snprintf(ruta, sizeof(ruta), E_SYS "/block/mmcblk0/%s/dev", nombre);
        in = open(ruta, O_RDONLY);
    }
    if (in < 0) return -1;
    n = read(in, buf, sizeof(buf) - 1);
    close(in);
    if (n <= 0) return -1;
    buf[n] = '\0';
    if (sscanf(buf, "%d:%d", &maj, &men) != 2) return -1;
    unlink(destino);
    if (mknod(destino, S_IFBLK | 0644, makedev(maj, men)) != 0) return -1;
    dprintf(2, "a13_rec: nodo creado %s = %d:%d\n", destino, maj, men);
    return 0;
}

/* Marca en el propio log del kernel: no necesita bloque, ni sistema de
 * ficheros, ni red.  Si esto aparece en la consola del arranque SIGUIENTE (via
 * pstore) queda probado que nuestro /init se ejecuto, aunque despues no
 * pudieramos escribir en ninguna parte. */
static void marca_en_kmsg(const char *que) {
    int fd = open(E_DEV "/kmsg", O_WRONLY | O_CLOEXEC);
    if (fd < 0) fd = open("/dev/kmsg", O_WRONLY | O_CLOEXEC);
    if (fd < 0) {
        dprintf(2, "a13_rec: sin kmsg (%s)\n", strerror(errno));
        return;
    }
    dprintf(fd, "<6>a13_rec: %s (pid %d, epoch %ld)\n", que, (int)getpid(),
            (long)time(NULL));
    close(fd);
}

/* Prueba viva de que este /init corrio, y de si pudo escribir en CAC. */
static int cuerpo_arranque(void) {
    char ruta[300];
    FILE *f;
    snprintf(ruta, sizeof(ruta), "%s/a13_arranque.txt", base);
    f = fopen(ruta, "a");
    if (!f) return 0;
    fprintf(f, "arranque: epoch=%ld pid=%d contador=%d\n",
            (long)time(NULL), (int)getpid(), ciclos);
    fclose(f);
    return 0;
}

static int cuerpo_contador(void) {
    char buf[32] = {0};
    char ruta[300];
    snprintf(ruta, sizeof(ruta), "%s/a13_rec_contador", base);
    int fd = open(ruta, O_RDWR | O_CREAT, 0644);
    if (fd < 0) return 0;
    if (read(fd, buf, sizeof(buf) - 1) > 0) ciclos = atoi(buf);
    ciclos++;
    if (lseek(fd, 0, SEEK_SET) == 0 && ftruncate(fd, 0) == 0) {
        dprintf(fd, "%d\n", ciclos);
        fsync(fd);
    }
    close(fd);
    return 0;
}

static int cuerpo_vuelco(void) {
    char ruta[128];
    snprintf(ruta, sizeof(ruta), "%s/a13_kmsg_%02d_%03d.log", base, ciclos, t_actual);
    int fd = open(ruta, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        dprintf(fd, "=== a13_rec: arranque %d, anillo del kernel a t=%d s (%zu B)"
                    " leido con klogctl ===\n", ciclos, t_actual, anillo_n);
        write(fd, anillo, anillo_n);
        fsync(fd);
        close(fd);
    }
    return 0;
}

static void vuelca(int t) {
    int n = klogctl(3 /*SYSLOG_ACTION_READ_ALL*/, anillo, ANILLO - 1);
    if (n < 0) return;
    anillo_n = (size_t)n;
    anillo[n] = '\0';
    t_actual = t;
    con_cache(cuerpo_vuelco);
}

/* Consola del arranque ANTERIOR: PSTORE_RAM la deja en RAM y este kernel la
 * relée.  Se lee del espejo (/caja/sys/fs/pstore), sin tocar /sys de verdad. */
static void cosecha_pstore(void) {
    DIR *d;
    struct dirent *e;

    if (con_cache(NULL) != 0) return;   /* sin CAC no hay donde guardar la cosecha */
    int nuestra = (strcmp(base, MONTACAC) == 0);  /* si ya la tenia montada otro, no la desmonto */

    d = opendir(E_PSTORE);
    if (!d) {
        dprintf(2, "a13_rec: %s no existe (%s): pstore no registrada\n",
                E_PSTORE, strerror(errno));
        if (nuestra) umount(MONTACAC);
        return;
    }
    while ((e = readdir(d)) != NULL) {
        char ruta[256], dest[160];
        int in, out, n;
        char *pedazo = malloc(TOPE_PSTORE);
        if (!pedazo) continue;
        snprintf(ruta, sizeof(ruta), "%s/%s", E_PSTORE, e->d_name);
        in = open(ruta, O_RDONLY);
        if (in < 0) { free(pedazo); continue; }
        n = read(in, pedazo, TOPE_PSTORE);
        close(in);
        if (n <= 0) { free(pedazo); continue; }
        snprintf(dest, sizeof(dest), "%s/a13_pstore_%02d_%s", base, ciclos, e->d_name);
        out = open(dest, O_WRONLY | O_CREAT | O_TRUNC, 0644);
        if (out >= 0) { write(out, pedazo, n); fsync(out); close(out); }
        free(pedazo);
    }
    closedir(d);
    if (nuestra) umount(MONTACAC);
}

static int cuerpo_estado(void) {
    char ruta[300];
    int fd;
    FILE *f;
    char proc_cmd[256], proc_mounts[256], proc_dir[256];

    snprintf(ruta, sizeof(ruta), "%s/a13_estado.txt", base);
    snprintf(proc_cmd, sizeof(proc_cmd), "%s/cmdline", E_PROC);
    snprintf(proc_mounts, sizeof(proc_mounts), "%s/mounts", E_PROC);
    snprintf(proc_dir, sizeof(proc_dir), "%s", E_PROC);

    fd = open(ruta, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return 0;
    f = fdopen(fd, "w");
    if (!f) { close(fd); return 0; }

    fprintf(f, "=== a13_rec estado: arranque %d, t=%d s, epoch=%ld ===\n",
            ciclos, t_actual, (long)time(NULL));

    fprintf(f, "\n--- cmdline ---\n");
    {
        FILE *g = fopen(proc_cmd, "r");
        if (g) { char buf[1024]; if (fgets(buf, sizeof(buf), g)) fputs(buf, f); fclose(g); }
    }

    fprintf(f, "\n--- montajes ---\n");
    FILE *m = fopen(proc_mounts, "r");
    if (m) { char linea[512]; while (fgets(linea, sizeof(linea), m)) fputs(linea, f); fclose(m); }

    fprintf(f, "\n--- procesos ---\n");
    DIR *d = opendir(proc_dir);
    if (d) {
        struct dirent *e;
        while ((e = readdir(d)) != NULL) {
            char p[300], cmd[512];
            int c;
            if (e->d_name[0] < '0' || e->d_name[0] > '9') continue;
            snprintf(p, sizeof(p), "%s/%s/cmdline", E_PROC, e->d_name);
            c = open(p, O_RDONLY);
            fprintf(f, "  pid %-7s ", e->d_name);
            if (c >= 0) {
                int n = read(c, cmd, sizeof(cmd) - 1);
                close(c);
                if (n > 0) {
                    cmd[n] = '\0';
                    for (int i = 0; i < n; i++) if (cmd[i] == '\0') cmd[i] = ' ';
                    fprintf(f, "%s\n", cmd);
                } else {
                    fprintf(f, "(sin cmdline: kernel o zombie)\n");
                }
            } else {
                fprintf(f, "(no legible)\n");
            }
        }
        closedir(d);
    }

    fprintf(f, "\n--- bloques que ve el kernel (sysfs) ---\n");
    DIR *bd = opendir(E_SYS "/block");
    if (bd) {
        struct dirent *e;
        while ((e = readdir(bd)) != NULL) {
            char sub[300];
            DIR *p2;
            fprintf(f, "  %s", e->d_name);
            snprintf(sub, sizeof(sub), "%s/block/%s", E_SYS, e->d_name);
            p2 = opendir(sub);
            if (p2) {
                struct dirent *q;
                int primero = 1;
                while ((q = readdir(p2)) != NULL) {
                    if (q->d_name[0] < 'm') continue;
                    if (!primero) fprintf(f, ",");
                    fprintf(f, " %s", q->d_name);
                    primero = 0;
                }
                closedir(p2);
            }
            fprintf(f, "\n");
        }
        closedir(bd);
    } else {
        fprintf(f, "  (sin %s: el MMC no llego a sondata)\n", E_SYS "/block");
    }
    fclose(f);
    return 0;
}

/* Marca de recovery en misc, en el formato que lee LK: bootloader_message con
 * command[32] en el offset 0.  Solo escribimos command y status (64 B). */
static int cuerpo_misc(void) {
    char buf[64] = {0};
    memcpy(buf, "boot-recovery", 13);
    nodo_bloque("mmcblk0p10", E_DEV "/block/mmcblk0p10");
    for (const char **p = misc_paths; *p; p++) {
        int fd = open(*p, O_WRONLY);
        if (fd < 0) continue;
        ssize_t w = write(fd, buf, sizeof(buf));
        fsync(fd);
        close(fd);
        dprintf(2, "a13_rec: misc %s escrito=%zd\n", *p, w);
        return 0;
    }
    dprintf(2, "a13_rec: no encontre la particion misc\n");
    return -1;
}

static void cierra_y_reinicia(void) {
    /* Ultimo esfuerzo de estado ANTES de decidir el reinicio: es la foto de lo
     * que el arranque A13 consiguio montar y levantar. */
    con_cache(cuerpo_estado);
    sync();
    if (ciclos >= CICLOS_MAX) {
        dprintf(2, "a13_rec: corte %d, tope alcanzado: HALT (no hay bucle)\n", ciclos);
        reboot(LINUX_REBOOT_CMD_HALT);
        return;
    }
    if (ciclos >= 2) {
        /* Ya cosechamos la consola del arranque anterior: toca irse a TWRP. */
        con_cache(cuerpo_misc);
        sync();
    }
    reboot(LINUX_REBOOT_CMD_RESTART);
}

int main(void) {
    int trabajo_hecho = 0;

    anillo = malloc(ANILLO);
    if (!anillo) return 1;

    /* Paso 0: espejo de devtmpfs/proc/sys/pstore en /caja.  Sin esto la caja
     * esta ciega (el ramdisk trae /dev vacio). */
    abrir_espejo();

    /* Unico intento en t=0: marcar en el log del nucleo.  Montar CAC aqui es
     * inutil: MEDIDO, en t=0 el MMC todavia no esta sondata por devtmpfs. */
    marca_en_kmsg("init de caja negra en marcha (espejo montado)");

    pid_t nino = fork();
    if (nino == 0) {
        for (int t = PASO; t <= HASTA; t += PASO) {
            sleep(PASO);

            /* Primer momento en que el bloque existe: contador, marca y cosecha
             * de pstore del arranque anterior (la consola completa). */
            if (!trabajo_hecho && con_cache(NULL) == 0) {
                trabajo_hecho = 1;
                marca_en_kmsg("CAC montada: contador, marca y cosecha pstore");
                con_cache(cuerpo_contador);
                con_cache(cuerpo_arranque);
                cosecha_pstore();
            }

            vuelca(t);
        }
        marca_en_kmsg("ventana cerrada: decido reinicio o parada");
        con_cache(cuerpo_estado);
        cierra_y_reinicia();
        _exit(0);
    }

    /* Padre: devolvemos el mando al init real sin cambiar de pid. */
    static char *init_argv[] = {(char *)"init", NULL};
    execv("/real_init", init_argv);

    /* Sin pid 1 el kernel panica; lo decimos antes de que calle. */
    dprintf(2, "a13_rec: execv /real_init fallo: %s\n", strerror(errno));
    sync();
    return 1;
}
