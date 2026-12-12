# Manual de usuario de NeoMillie

[English](manual.md) | [Español](manual.es.md) | [Français](manual.fr.md) | [Deutsch](manual.de.md) | [Italiano](manual.it.md) | [日本語](manual.ja.md)

Para NeoMillie y NeoMillieCD 0.6.0 en la Analogue Pocket.

NeoMillie permite jugar a juegos de Neo Geo en la Analogue Pocket. Está portado del RTL de Neo Geo del proyecto MiSTer.
NeoMillie ejecuta los juegos de cartucho como una consola doméstica (AES) o una placa recreativa (MVS), y NeoMillieCD,
los discos de Neo Geo CD. Los dos son cores de openFPGA. Ninguno incluye BIOS, juegos ni discos: los pones tú.

Los nombres de los ajustes aparecen aquí en inglés, tal como los muestra la Pocket.

## Contenido

1. [Qué necesitas](#qué-necesitas)
2. [Arrancar un juego](#arrancar-un-juego)
3. [Controles](#controles)
4. [El menú del core de cartuchos](#el-menú-del-core-de-cartuchos)
5. [El menú del core de CD](#el-menú-del-core-de-cd)
6. [Juegos de cartucho](#juegos-de-cartucho)
7. [Imágenes de disco](#imágenes-de-disco)
8. [Tiempos de carga y velocidad](#tiempos-de-carga-y-velocidad)
9. [Partidas guardadas](#partidas-guardadas)
10. [Cosas que hace un juego y parecen fallos](#cosas-que-hace-un-juego-y-parecen-fallos)
11. [Si algo va mal](#si-algo-va-mal)

## Qué necesitas

Descarga los dos zips de [Releases](https://github.com/uniplexed/neomillie/releases) y descomprime cada uno en la raíz de
la tarjeta SD, combinando las carpetas. Después añade tus propios ficheros. Si nunca has preparado un core de Neo Geo, [Getting started](getting-started.md)
va de una tarjeta vacía a un juego de cartucho, en inglés.

Para juegos de cartucho, en `Assets/ng/common/`:

| Fichero | Qué es |
|---|---|
| `uni-bios_4_0.rom` | La UniBIOS 4.0 |
| `000-lo.lo` | La ROM LO |
| `sfix.sfix` | La capa de texto de la BIOS |
| Una carpeta por juego | Las ROM del juego con la organización Darksoft: `srom`, `prom`, `crom0`, `m1rom`, `vroma0`, y `prom1` si el juego la tiene |

Cada carpeta de juego se llama como espera su entrada en la lista del core. Si ya usas el core Neo Geo Overdrive, tu BIOS
y tus carpetas de juegos sirven aquí tal como están. [Juegos de cartucho](#juegos-de-cartucho) explica cómo saber el
nombre de cada carpeta.

Para discos, en `Assets/ngcd/common/`:

| Fichero | Qué es |
|---|---|
| `uni-bioscd.rom` | La UniBIOS CD, de 524.288 bytes exactos. El core la carga por su nombre |
| `000-lo.lo` | La ROM LO |
| Una carpeta por disco | El `.cue` del disco con su `.bin` al lado, por ejemplo `Metal Slug/Metal Slug.cue` y `Metal Slug.bin` |

Cada disco tiene que ser un CUE con un BIN. [Imágenes de disco](#imágenes-de-disco) explica cómo convertir los demás
formatos.

Los dos cores arrancan la UniBIOS. También pueden usar una BIOS original: pon su fichero junto a la UniBIOS y elígela
en la entrada BIOS de Core Settings. El Pocket recuerda la elección para la próxima vez, y Reset All to Defaults vuelve a
la UniBIOS cuando sales con Quit y vuelves a abrir el core (Reset Core mantiene la BIOS ya cargada). El core no adapta la BIOS al menú, así que la BIOS tiene que corresponder a la consola elegida en el menú:

| Core | Ajuste | BIOS |
|---|---|---|
| Cartuchos | AES/MVS activado (MVS) | `sp-s2.sp1` |
| Cartuchos | AES/MVS desactivado (AES) | `neo-epo.sp1` |
| CD | CD/CDZ desactivado | `top-sp1.bin` |
| CD | CD/CDZ activado | `neocd.bin` |

Con una BIOS original, Region no hace nada en el core de cartuchos, y `neocd.bin` se detiene en la comprobación de
protección de los discos protegidos. Con una BIOS original solo se ha comprobado que arranca un juego, así que los
informes son bienvenidos.

## Arrancar un juego

Core de cartuchos: en la Pocket abre openFPGA, luego Neo Geo, y elige un juego de la lista. El core carga la BIOS y las ROM
del juego y arranca.

Core de CD: abre openFPGA, luego Neo Geo CD, luego NeoMillieCD. La BIOS se carga y muestra su propia pantalla. Abre el
menú de la Pocket, entra en Core Settings y elige el `.cue` del disco en la entrada Disc. La BIOS encuentra el disco y lo
arranca. Para cambiar de disco, elige otro `.cue` de la misma forma. Para un juego que pide otro disco, usa Lid Open
en el menú.

> **Carga el `.cue` de un disco hecho con el NeoMillie Converter.** La entrada Disc solo muestra archivos `.cue`, y el
> `.cue` es lo que hace que la música suene bien en todos los juegos. Si tu disco todavía no es un `.cue` con un solo
> `.bin`, conviértelo antes con el NeoMillie Converter.

Para salir de cualquiera de los dos cores, abre el menú de la Pocket y elige Quit. En ese momento la Pocket escribe tus
partidas en la tarjeta SD, así que sal con Quit en lugar de apagar la Pocket a mitad de juego.

## Controles

| Pocket | Neo Geo |
|---|---|
| Cruceta | Palanca |
| A, B, X, Y | A, B, C, D |
| Start | Start |
| Select | Select en la consola doméstica, y una moneda en modo recreativa |
| L | A y B a la vez, A, B y C a la vez, o turbo |
| R | C y D a la vez, A, B y C a la vez, o turbo |

Lo que hacen L y R se elige en [L/R Buttons](#lr-buttons). Un segundo mando, conectado al Dock, es el jugador 2.

## El menú del core de cartuchos

Con un juego en marcha, abre el menú de la Pocket y entra en Core Settings. La Pocket muestra los ajustes del core en el
orden de abajo, con los mismos números que la imagen. En la Pocket forman una sola lista seguida, sin los nombres de
grupo.

![El menú del core de cartuchos, con el valor por defecto de cada ajuste](img/menu-cart.svg)

Casi todos los ajustes actúan al momento. Cuatro reinician el juego al cambiarlos: Reset Core, AES/MVS, Region y CPU Overclock
, así que guarda la partida antes de tocarlos.

La Pocket recuerda todos los ajustes para la próxima vez, salvo MVS DIP, Memory Card Unplugged, Mute y ADPCM-A Channel,
que vuelven a su valor por defecto cada vez que abres el core.

### Sistema

1. Reset Core. Reinicia la consola. Antes, el core escribe la tarjeta de memoria en la SD, y en modo MVS también la RAM
   de respaldo, así que al reiniciar no pierdes ninguna partida.

2. AES/MVS. Activado es la placa recreativa (MVS), y es el valor por defecto; desactivado es la consola doméstica (AES).
   La UniBIOS sigue este ajuste por sí sola: la opción SYSTEM del menú propio de la UniBIOS no tiene efecto aquí. En modo
   MVS, Select mete una moneda y el juego guarda su configuración y sus récords en la RAM de respaldo. Cambiarlo reinicia
   el juego.

3. Region. Japan, USA o Europe, o From the BIOS, el valor por defecto, para dejar la elección al ajuste propio de la
   UniBIOS. Los juegos usan la región para elegir el idioma, y algunos para mostrar u ocultar la sangre. Solo funciona con
   la UniBIOS: una BIOS original lleva su región grabada, y este ajuste no la cambia. Cambiarlo reinicia el juego.

4. MVS DIP. Los interruptores DIP de la placa recreativa. Settings abre el menú de pruebas y configuración de la placa,
   Freeplay permite jugar sin monedas y Freeze detiene el juego mientras está activado. La lista ofrece también cada
   pareja y los tres juntos. Si Settings no hace nada, usa Reset Core con Settings activado.

5. Memory Card Unplugged. La consola deja de ver la tarjeta de memoria. Sirve para los juegos que preguntan por la
   tarjeta cada vez que arrancan, si no quieres que lo hagan.

6. CPU Overclock. La velocidad del procesador principal de la consola: 12 MHz como el original, 16 MHz o 24 MHz. Con un
   procesador más rápido cabe más trabajo en cada fotograma, así que las escenas que se ralentizan en una consola real
   se ralentizan menos. El juego en sí no va más deprisa, porque su ritmo sigue los 60 fotogramas por segundo de la
   pantalla. El sonido y los tiempos de la imagen no cambian. Cambiarlo reinicia el juego. Reemplaza al overclock de
   CPU del core Neo Geo Overdrive: 24 MHz es la velocidad de procesador de su ajuste, 16 MHz es un paso intermedio, y
   aquí el valor por defecto es el original de 12 MHz. Overdrive además deja que el procesador escriba directamente en
   la memoria de video. Este core mantiene el chip de video de la consola en medio y hace esperar al procesador
   acelerado. Algunos juegos no toleran un procesador más rápido: Pulstar pierde todo el sonido por encima de 12 MHz,
   así que juégalo a 12 MHz.

### Vídeo

7. PAL Output. Pone la imagen de la consola a 50 fotogramas por segundo, los de la norma PAL, como una consola europea.
   Desactivado, el valor por defecto, son 60. Con él activado los juegos van un poco más lentos. La imagen conserva sus
   224 líneas.

8. 320/304 H Video Output. Activado muestra las 320 columnas que dibuja la consola. Desactivado, el valor por defecto,
   muestra las 304 centrales y oculta las columnas de los bordes, donde muchos juegos dejan restos gráficos.

9. Video Scaler output. La forma de la imagen en la pantalla de la Pocket: 19:15, 160:144, 4:3 o 16:9. La primera es el
   valor por defecto. La opción 16:9 está pensada para un televisor conectado al Dock.

10. Screen X Position. Mueve la imagen a izquierda o derecha, de -32 a 32 píxeles. Un número positivo la mueve a la
    derecha.

11. Screen Y Position. Mueve la imagen arriba o abajo, de -16 a 16 líneas. Un número positivo la mueve hacia abajo.

### Audio

12. Stereo Mix. Mezcla los canales izquierdo y derecho: None, 25%, 50% o 100%, que es mono. Algunos juegos ponen un
    sonido solo en un lado, y con auriculares eso cansa; un poco de mezcla lo suaviza.

13. Mute. Silencia una o varias de las cuatro fuentes del chip de sonido: la música FM, las muestras cortas (A), las
    muestras largas (B) y los canales de onda cuadrada (PSG). La lista tiene todas las combinaciones.

14. ADPCM-A Channel. Las muestras cortas suenan por seis canales. Este ajuste silencia uno de ellos, o deja sonar uno
    solo (Solo).

Mute y ADPCM-A Channel sirven para escuchar cómo construye un juego su sonido. Para jugar, déjalos en None.

### Controles

<a id="lr-buttons"></a>

15. L/R Buttons. Qué botones de la Neo Geo pulsan L y R.

| Ajuste | L | R |
|---|---|---|
| A+B / C+D, por defecto | A y B | C y D |
| ABC / C+D | A, B y C | C y D |
| A+B / ABC | A y B | A, B y C |
| Turbo / C+D | turbo | C y D |
| A+B / Turbo | A y B | turbo |

Turbo / C+D y A+B / Turbo convierten un botón superior en tecla de turbo. Mientras la mantienes, cada uno de A, B, C y D
que también mantengas se pulsa y se suelta una y otra vez, a la velocidad de Turbo Rate. Al soltar la tecla de turbo
vuelven a ser botones normales, así que mantener solo A sigue cargando el disparo. La tecla de turbo sola no pulsa nada.

16. Turbo Rate. La velocidad del turbo: 10, 15 o 30 pulsaciones por segundo. 15 es el valor por defecto. Un juego que no
    lee los botones en cada fotograma puede perder pulsaciones a 30; en ese caso elige una velocidad menor.

## El menú del core de CD

El core de CD no tiene AES/MVS, MVS DIP ni Memory Card Unplugged. Tiene cuatro ajustes propios: tres al principio, y
Lid Open después de CPU Overclock. El resto son los mismos que en el core de cartuchos y hacen lo mismo.

![El menú del core de CD, con el valor por defecto de cada ajuste](img/menu-cd.svg)

Reset Core, CD/CDZ, Region, Fast Loading y CPU Overclock reinician el juego. Tras un reinicio la BIOS arranca de nuevo y el disco sigue
puesto. La Pocket lo recuerda todo salvo Lid Open, Mute y ADPCM-A Channel.

1. Reset Core. Reinicia la consola, después de escribir la tarjeta de memoria en la SD.

2. CD/CDZ. Elige qué consola reproduce el core. Desactivado, el valor por defecto, es la primera Neo Geo CD, que lee el
   disco a velocidad simple. Activado es la CDZ, que lee a doble velocidad y por eso tarda más o menos la mitad en
   cargar. La UniBIOS sigue este ajuste por sí sola. Cambiarlo reinicia el juego.

3. Region. US, EU, JP o AS (Asia). US es el valor por defecto. Es la región que declara la propia consola, y los juegos
   la usan igual que el ajuste Region del core de cartuchos. Cambiarla reinicia el juego.

4. Fast Loading (beta). Lee los datos del disco a cuatro veces la velocidad simple, con CD/CDZ activado o no. La música
   del disco sigue sonando a velocidad normal. Solo está probado con la UniBIOS y en pocos discos: si un juego se
   comporta mal con él, lo primero es desactivarlo. Viene activado. Para cargar como la consola original, desactívalo:
   el disco se lee entonces a velocidad simple con CD/CDZ desactivado, como en la primera Neo Geo CD, y a velocidad
   doble con CD/CDZ activado, como en la CDZ. Deja CPU Overclock en 12 MHz (original) para la velocidad del procesador
   de la consola. Cambiarlo reinicia el juego.

5. CPU Overclock. Igual que en el core de cartuchos. Con un disco además acorta un poco las cargas, porque parte de cada
   carga la hace el propio procesador. Algunos juegos no lo toleran: Pulstar pierde los efectos de sonido por encima de
   12 MHz, así que juégalo a 12 MHz.

6. Lid Open. La tapa de la consola, para cambiar de disco con un juego en marcha. Actívalo, elige el `.cue` del otro
   disco en la entrada Disc de Core Settings y desactívalo. La consola ve la tapa abrirse y cerrarse, como una Neo Geo CD
   real, y la unidad lee el disco nuevo; lo que pasa después depende de la BIOS y del juego. Está desactivado cada vez que
   abres el core.

Los ajustes 7 a 16 son PAL Output, 320/304 H Video Output, Video Scaler output, Screen X Position, Screen Y Position,
Stereo Mix, Mute, ADPCM-A Channel, L/R Buttons y Turbo Rate, tal como se describen arriba. Con un disco cambian dos cosas: Stereo Mix
mezcla también la música del disco, y Mute no silencia esa música. Además, la fuente B de Mute no hace nada, porque la
Neo Geo CD no tiene muestras largas.

## Juegos de cartucho

El core lee cada juego como una carpeta de ficheros ROM descifrados con la organización Darksoft, dentro de
`Assets/ng/common/`. Son las carpetas que usa el core Neo Geo Overdrive, y las carpetas Darksoft descomprimidas que acepta
el core Neo Geo de MiSTer. Los ficheros no llevan extensión:

| Fichero | Qué contiene |
|---|---|
| `prom` | El programa del 68000 |
| `prom1` | El resto del programa, solo en los juegos que lo tienen |
| `srom` | La capa de texto del juego |
| `m1rom` | El programa de sonido del Z80 |
| `vroma0` | Las muestras de sonido |
| `crom0` | Los sprites |

### El nombre de la carpeta

Cada juego de la lista del core es un fichero JSON en `Assets/ng/uniplexed.NeoMillie/`, con el nombre del juego. Un set
clon (otra edición, un bootleg o un hack) está en su carpeta `_alternatives/`, que la Pocket muestra como una carpeta. Ábrelo
con un editor de texto: `data_path` es el nombre de la carpeta que espera el juego, y `data_slots` la lista de ficheros
que carga. El nombre es el nombre corto del set, normalmente el de MAME:

| Juego | Carpeta |
|---|---|
| Metal Slug | `mslug` |
| Metal Slug X | `mslugx` |
| Metal Slug 3 | `mslug3` |
| The King of Fighters '98 | `kof98` |
| Garou - Mark of the Wolves | `garou` |

La tarjeta SD queda así:

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0
        mslug3/
            prom  prom1  srom  m1rom  vroma0  crom0

La lista muestra todos los juegos que admite el core, esté o no su carpeta en la tarjeta. Al arrancar un juego con la
carpeta ausente o incompleta, la Pocket se detiene con un error que nombra el slot sin fichero: `PROG` es `prom`,
`PROG1` es `prom1`, `SROM` es `srom`, `MROM` es `m1rom`, `VROM` es `vroma0` y `CROM` es `crom0`.

### Ver solo tus juegos

Para ver solo los juegos que tienes en la tarjeta, ejecuta
`uniplexed-NeoMillie-games.py`, que el zip del core deja en la raíz de la tarjeta. Necesita Python 3.8 o posterior (en
Windows el comando puede ser `py` en vez de `python`). Desde la raíz de la tarjeta:

    python uniplexed-NeoMillie-games.py

Mueve el JSON de cada juego al que le falta un fichero a `uniplexed-NeoMillie-hidden/`, en la raíz de la tarjeta, y dice
cuántos juegos quedan en la lista. Vuelve a ejecutarlo cuando añadas juegos: los que ya tienen sus ficheros en la
tarjeta vuelven a la lista. Descomprimir una versión nueva del core sobre la tarjeta devuelve la lista completa, así que
ejecútalo también después de actualizar. También pasa a `_alternatives/` la tarjeta de memoria de un set
clon guardada con la 0.6.1 o anterior, que es donde la Pocket la busca ahora. Para volver a ver todos los juegos:

    python uniplexed-NeoMillie-games.py --all

### Sets de MAME

El core no lee zips de MAME, y el conversor no los convierte. La Pocket no abre zips, y un set de MAME reparte el juego
en muchos ficheros de chip cuyos nombres y orden cambian de un juego a otro. Además, muchos de los juegos tardíos (de The
King of Fighters '99 en adelante, Garou, Metal Slug 3 a 5 y otros) están cifrados en los sets de MAME, y ni el core ni el
conversor los descifran. Los sets Darksoft ya vienen descifrados.

### Un fichero por juego: `.mlz` y `.neo`

Un juego puede ser un solo fichero en lugar de una carpeta de ficheros de chip. Hay dos clases:

- `.neo`: el juego entero en un fichero sin comprimir, con la estructura que usa MiSTer.
- `.mlz`: el mismo juego comprimido con [MillieLZ](https://github.com/uniplexed/millielz). Ocupa menos, y el core lo
  descomprime mientras lo carga.

Ninguno de los dos necesita un fichero JSON. Los juegos en carpetas Darksoft siguen funcionando igual. La Pocket carga el
fichero con su barra de carga, y después el core dibuja su propia barra mientras descomprime el juego.

Puedes elegir otro juego desde el menú del core, salvo al pasar de un juego `.mlz` o `.neo` a otro: la imagen se queda
congelada. Elige Quit primero y después el juego nuevo.

La pestaña Cartridges del NeoMillie Converter los crea. Admite carpetas Darksoft, sets Darksoft en `.zip`, y ficheros
`.neo` y `.mlz`. *Add folder…* también encuentra los juegos que están más abajo en la carpeta: una carpeta con `prom` y
`crom0` es un juego y no se sigue buscando dentro de ella. La pestaña tiene los mismos botones y opciones que la de Discs,
y una elección más, el formato:

- *Compressed (.mlz)*, el predeterminado;
- *One file (.neo)*;
- *Darksoft folder*, para volver a convertir un `.neo` o un `.mlz` en ficheros de chip.

Con *SD card layout* activado, elige la raíz de la tarjeta SD. Un `.mlz` o un `.neo` va a
`Assets/ng/uniplexed.NeoMillie/`, y una carpeta Darksoft, a `Assets/ng/common/<set>/`.

El nombre de un fichero es el título de la lista de juegos cuando el juego está en la lista, como
`Metal Slug - Super Vehicle-001`, y el nombre de la carpeta o del fichero cuando no está. Los caracteres que FAT y exFAT
no admiten se convierten en espacios. Si entonces hay dos nombres iguales, se añade el nombre del set entre corchetes. Haz
doble clic en un nombre para cambiarlo.

Algunos juegos, como Metal Slug 5, necesitan ajustes propios para funcionar. El conversor los guarda en el fichero.
Reconoce un juego por su nombre en la lista y, si el fichero se llama de otra forma, por el número de catálogo que hay
dentro de la ROM. Cuando una fila dice *done, not in the game list*, el juego se ha convertido pero no ha recibido
ajustes, así que solo funciona si no necesita ninguno.

Cada fichero se escribe con un nombre temporal, se vuelve a leer y se compara con el origen, y solo entonces se le pone
su nombre. Un error o *Cancel* no dejan ningún fichero. Un juego que ya está en el destino se salta, salvo que
*Overwrite* esté activado. Tus ficheros solo se leen. El conversor tiene en memoria un juego cada vez, hasta unos 100 MB,
y comprime sus partes en paralelo.

El script hace lo mismo:

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]

Los sets de MAME y los `.neo` cifrados no se leen. Para una carpeta Darksoft el formato es `darksoft` y DEST es la
carpeta que contiene los juegos, `Assets/ng/common` en la tarjeta.

## Imágenes de disco

El core lee un disco como un `.cue` que nombra un `.bin` o un `.mlcd`, con pistas de tipo `MODE1/2352` y `AUDIO`.

Cualquier otro formato hay que convertirlo antes con la pestaña Discs del NeoMillie Converter, que viene adjunto a cada
[release](https://github.com/uniplexed/neomillie/releases). La pestaña Cartridges, para los juegos, se describe en
[Un fichero por juego](#un-fichero-por-juego-mlz-y-neo). El conversor lee:

- un `.cue` con ficheros BIN, ISO o WAV, uno por pista o compartidos, audio big-endian (`MOTOROLA`), o audio MP3, OGG,
  FLAC, APE u Opus;
- CloneCD (`.ccd` con su `.img`), Alcohol 120% (`.mds` con su `.mdf`, versión 1), Nero (`.nrg`) y DiscJuggler (`.cdi`,
  versiones 2, 3 y 3.5);
- CHD (`.chd`).

El conversor no modifica tus ficheros y escribe una carpeta por disco con un CUE y un BIN. Escribe cada disco con un
nombre temporal y solo le pone el definitivo cuando está completo, así que un disco que falla o se cancela no deja nada.
Si un disco ya está en el destino, lo salta, salvo que pidas sobrescribirlo. Rechaza las pistas `MODE2` y los discos con
más de una sesión, que los juegos de Neo Geo CD no usan.

Con *Compressed* en la ventana, o `--mlcd` en el script, cada disco queda en un `.mlcd` en lugar del BIN. Los tres discos
que medimos quedaron entre la mitad y dos tercios de su tamaño. No se pierde nada de lo que el juego lee ni
de la música. Fast Loading funciona como con un BIN. El conversor escribe primero el
BIN, lo comprime, compara el `.mlcd` con él sector por sector y después lo borra, así que el destino necesita lugar para
los dos mientras convierte un disco. Solo el core NeoMillieCD lee los `.mlcd`: guarda el BIN para otros cores y emuladores.

La compresión es [MillieLZ](https://github.com/uniplexed/millielz), que hicimos para cores de FPGA en la Pocket. Otros cores también
pueden usarla.

### La ventana

Descarga el zip de tu sistema y descomprímelo:

| Sistema | Fichero |
|---|---|
| Windows x64 | `NeoMillie-Converter-windows-x64.zip` |
| macOS en Apple Silicon | `NeoMillie-Converter-macos-arm64.zip` |
| Linux x64 | `NeoMillie-Converter-linux-x64.zip` |

Cada programa está hecho con PyInstaller y lleva dentro su propio intérprete de Python, la biblioteca
Tcl/Tk que dibuja la ventana y las bibliotecas que usa Python, como zlib. El de Linux lleva además
las bibliotecas X11, fontconfig y FreeType que necesita la ventana. No hay que instalar nada para usarlo, y por eso cada
zip ocupa entre 7 y 9 MB, frente a los 56 KB de los scripts. ffmpeg y chdman no van dentro: consulta [ffmpeg y
chdman](#ffmpeg-y-chdman). Las licencias de todo lo que llevan están en `THIRD-PARTY-LICENSES.txt`, dentro de cada zip.

Los programas no están firmados. La primera vez, Windows SmartScreen pregunta: elige *More info* y luego *Run anyway*. En
macOS, abre la app una vez, cierra el mensaje de que no se puede comprobar y luego, en Ajustes del Sistema, Privacidad y
seguridad, elige *Open Anyway*. No hay versión para Mac con Intel: usa el script de abajo con Python.

#### Paso a paso

1. Abre el programa y elige la pestaña *Discs*. La ventana empieza vacía. La pestaña *Cartridges* tiene los mismos
   botones y opciones para los juegos.

   ![La ventana del conversor, vacía](img/converter-step1-empty.png)

2. Añade tus discos. *Add discs…* elige ficheros de imagen (`.cue`, `.chd`, `.ccd`, `.mds`, `.nrg`, `.cdi`);
   *Add folder…* elige una carpeta y encuentra todos los discos que hay en ella y en sus subcarpetas. Cada disco ocupa
   una fila con su nombre, su formato y su estado. El nombre es como se llamarán la carpeta y los ficheros del disco en
   la tarjeta SD: haz doble clic en él para cambiarlo. *Remove* quita de la lista las filas seleccionadas.
3. Elige adónde van los discos con *Browse…*. Con *SD card layout* activado, elige la raíz de la tarjeta SD y cada disco
   va a `Assets/ngcd/common/`, donde el core lo busca. Con la opción desactivada, los discos van a la carpeta que
   elijas. Si un disco ya está allí, el conversor lo salta, salvo que *Overwrite* esté activado.
   *Compressed (.mlcd, NeoMillieCD core only)* escribe un `.mlcd` en lugar del BIN, como se explica arriba.

   ![Cuatro discos añadidos, la tarjeta SD como destino y un CHD que necesita chdman](img/converter-step2-added.png)

4. Mira la columna de estado. Un disco que dice *needs chdman* o *needs ffmpeg* espera a ese programa. Instálalo
   (consulta [ffmpeg y chdman](#ffmpeg-y-chdman)), o pulsa *Locate…* junto al nombre del programa, en *Tools*, y elige
   el programa. El disco pasa entonces a *pending*.

   ![chdman localizado: todos los discos están pendientes](img/converter-step3-tools.png)

5. Pulsa *Convert*. La barra *Disc* sigue el disco que se está convirtiendo, y *Total*, la lista entera. *Cancel*
   detiene la conversión: el disco que se estaba convirtiendo se descarta entero, sin nada escrito a medias, y los
   discos ya terminados se conservan.

   ![Dos discos terminados y el tercero convirtiéndose](img/converter-step4-converting.png)

6. Cuando todas las filas dicen *done*, los discos están listos: una carpeta por disco, cada una con un `.cue` y un
   `.bin` o un `.mlcd`. Pon la tarjeta SD en la Pocket y, en Core Settings del core de CD, elige el `.cue` del disco en la entrada
   Disc. Un disco que ha fallado dice por qué en su fila; los demás se convierten igualmente.

   ![Todos los discos terminados](img/converter-step5-done.png)

La ventana recuerda el destino, si *SD card layout* y *Compressed* están activados y dónde están ffmpeg y `chdman`.

### El script

`NeoMillie-Converter-python.zip` contiene el mismo conversor como scripts de Python, para cualquier sistema con Python
3.8 o posterior:

    python cd_convert.py SOURCE... DEST [--name NAME] [--overwrite] [--mlcd]
    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]
    python converter_gui.py

SOURCE es una imagen de disco o una carpeta. Para la estructura del core, DEST es `<SD card>/Assets/ngcd/common`. El
nombre de cada disco es el de la imagen hasta su primer paréntesis o corchete, así que `Metal Slug (1996)(SNK)(Jp-US)[!]`
se convierte en `Metal Slug`; `--name` lo fija para un disco. En Linux la ventana puede necesitar el `python3-tk` de la
distribución.

### ffmpeg y chdman

Ninguno de los dos viene con el conversor. Los busca junto al conversor y en el PATH, y en la ventana puedes indicar
dónde están con *Locate…*.

| Necesario para | Windows | macOS | Debian y Ubuntu |
|---|---|---|---|
| Audio comprimido: ffmpeg | `winget install Gyan.FFmpeg` | `brew install ffmpeg` | `sudo apt install ffmpeg` |
| CHD: chdman | `chdman.exe` de [MAME](https://www.mamedev.org/) | `brew install rom-tools` | `sudo apt install mame-tools` |

## Tiempos de carga y velocidad

Tres ajustes cambian lo que tarda en cargar un disco. Los tiempos de la tabla suman siete cargas de The King of Fighters
'99, cronometradas por el propio core en una Pocket.

| CD/CDZ | Fast Loading | CPU Overclock | Siete cargas |
|---|---|---|---|
| Desactivado | Desactivado | 12 MHz | 66,3 s |
| Activado | Desactivado | 12 MHz | 38,4 s |
| Desactivado | Activado | 12 MHz | 27,8 s |
| Activado | Activado | 12 MHz | 27,8 s |
| Activado | Activado | 16 MHz | 24,5 s |
| Activado | Activado | 24 MHz | 23,6 s |

Fast Loading viene activado. Es el que más tiempo ahorra, pero sigue en beta. Para cargar como la consola original,
desactívalo y elige la consola con CD/CDZ. El CPU Overclock acorta poco las cargas; sirve sobre todo contra las
ralentizaciones en escenas cargadas, y 12 MHz es el original.

## Partidas guardadas

| Core | Guardado | Fichero en la tarjeta SD |
|---|---|---|
| Cartuchos | Tarjeta de memoria, una por juego | `Saves/ng/uniplexed.NeoMillie/`, con el nombre del juego, `.sav`; la de un set clon, en su `_alternatives/` |
| Cartuchos, modo MVS | RAM de respaldo: la configuración de la placa, los récords y la contabilidad | `Saves/ng/common/backup.bak` |
| CD | Tarjeta de memoria, una para todos los discos | `Saves/ngcd/common/uni-bioscd.sav` |

La Pocket escribe estos ficheros cuando eliges Quit, cuando entra en reposo y cuando la apagas desde su menú. El core los
escribe además en Reset Core. Hasta entonces, lo que guardas dentro de un juego solo está en la memoria de la consola.

Las partidas del core Neo Geo Overdrive no cargan en este, y no hay conversor.

### Save states

Los dos cores admiten los save states propios de la Pocket. Elige Save State en el menú de la Pocket para guardar el
juego justo donde está, y Load State para volver a ese punto. El estado lleva el nombre del juego; en el core de CD, el
del disco elegido en la entrada Disc.

Mientras se guarda o se carga un estado el juego se detiene. El estado del core de CD ocupa entre 3 y 3,6 MB en los
juegos que probamos, y guardarlo o cargarlo lleva un rato; la música del disco se calla y vuelve después. El estado del
core de cartuchos es mucho más pequeño. Los estados hechos con la 0.6.1 no cargan en la 0.6.2.

Un estado guarda la consola, no los archivos de la tarjeta SD: cárgalo con el mismo juego y, en el core de CD, con el
mismo disco. No sustituye al guardado propio del juego, que se escribe como se explica arriba.

## Cosas que hace un juego y parecen fallos

Fatal Fury 3 en CD deja la pantalla en negro casi un segundo justo después del primer "Fight" de un combate, y otra vez,
menos tiempo, al terminar un asalto. Lo hace el propio juego: apaga la imagen mientras cambia las voces del presentador por
las de los luchadores, un cuarto de megabyte que copia el procesador. Una consola real tarda lo mismo. Con el CPU Overclock a
24 MHz la copia, y con ella la pantalla negra, duran menos.

La opción SYSTEM de la UniBIOS muestra un tipo de consola y deja cambiarlo, pero en estos cores no tiene efecto: en
cartuchos manda AES/MVS, y en discos, CD/CDZ.

El juego se reinicia cuando cambias AES/MVS, Region, CD/CDZ, Fast Loading o el CPU Overclock. Así se aplica el ajuste nuevo; no es
un cuelgue.

## Si algo va mal

| Lo que ves | Qué comprobar |
|---|---|
| La BIOS de CD dice que no hay disco | El `.cue` nombra exactamente un `.bin`, en la misma carpeta y escrito igual. Sus pistas son `MODE1/2352` o `AUDIO`. Un CUE con ficheros `WAVE`, varias líneas `FILE` o `MODE1/2048` necesita el [conversor](#imágenes-de-disco) |
| Un disco deja de cargar o se comporta mal con Fast Loading activado | Desactiva Fast Loading y prueba otra vez |
| Un juego de cartucho se detiene con un error de slot sin fichero | Su carpeta en `Assets/ng/common/` tiene el nombre que espera la lista, y contiene todos los ficheros de [Juegos de cartucho](#juegos-de-cartucho) |
| La imagen se queda congelada al elegir otro juego | Para pasar de un juego `.mlz` o `.neo` a otro, elige Quit primero |
| Ha desaparecido una partida | Saliste del core sin pasar por Quit. Mira [Partidas guardadas](#partidas-guardadas) |
| Region no tiene efecto en un cartucho | Necesita la UniBIOS |
| La imagen sale cortada a izquierda o derecha | Activa 320/304 H Video Output, o muévela con Screen X Position |

Para cualquier otra cosa, abre una incidencia en
[github.com/uniplexed/neomillie](https://github.com/uniplexed/neomillie/issues) e indica el core, la versión, la BIOS, el
juego y los ajustes.

[architecture.md](architecture.md), en inglés, explica cómo están construidos los cores.
