# NeoMillie Benutzerhandbuch

[English](manual.md) | [Español](manual.es.md) | [Français](manual.fr.md) | [Deutsch](manual.de.md) | [Italiano](manual.it.md) | [日本語](manual.ja.md)

Für NeoMillie und NeoMillieCD 0.6.3 auf dem Analogue Pocket.

Mit NeoMillie spielst du Neo-Geo-Spiele auf dem Analogue Pocket. Der Core ist vom Neo-Geo-RTL des MiSTer-Projekts
portiert. Mit NeoMillie laufen Cartridge-Spiele wahlweise als Heimkonsole (AES) oder als Arcade-Platine (MVS), mit
NeoMillieCD Discs des Neo Geo CD. Beide sind openFPGA-Cores. BIOS, Spiele und Discs bringst du selbst mit.

Die Namen der Einstellungen stehen hier auf Englisch, so wie der Pocket sie anzeigt.

## Inhalt

1. [Was du brauchst](#was-du-brauchst)
2. [Ein Spiel starten](#ein-spiel-starten)
3. [Steuerung](#steuerung)
4. [Das Menü des Cartridge-Cores](#das-menü-des-cartridge-cores)
5. [Das Menü des CD-Cores](#das-menü-des-cd-cores)
6. [Cartridge-Spiele](#cartridge-spiele)
7. [Disc-Images](#disc-images)
8. [Ladezeiten und Geschwindigkeit](#ladezeiten-und-geschwindigkeit)
9. [Spielstände](#spielstände)
10. [Dinge, die ein Spiel tut und die wie Fehler aussehen](#dinge-die-ein-spiel-tut-und-die-wie-fehler-aussehen)
11. [Wenn etwas schiefgeht](#wenn-etwas-schiefgeht)

## Was du brauchst

Lade die beiden Zip-Dateien von [Releases](https://github.com/uniplexed/neomillie/releases) herunter und entpacke beide
ins Hauptverzeichnis der SD-Karte. Gleichnamige Ordner führst du dabei zusammen. Danach legst du deine eigenen Dateien
dazu. Wenn du noch nie einen Neo-Geo-Core eingerichtet hast, führt [Getting started](getting-started.md) von einer leeren
Karte bis zu einem Modulspiel, auf Englisch.

Für Cartridge-Spiele, in `Assets/ng/common/`:

| Datei | Was es ist |
|---|---|
| `uni-bios_4_0.rom` | Das UniBIOS 4.0 |
| `000-lo.lo` | Das LO-ROM |
| `sfix.sfix` | Die Textebene des BIOS |
| Ein Ordner pro Spiel | Die ROMs des Spiels im Darksoft-Aufbau: `srom`, `prom`, `crom0`, `m1rom`, `vroma0` und `prom1`, wenn das Spiel eines hat |

Jeder Spielordner muss so heißen, wie es sein Eintrag in der Liste des Cores erwartet. Wenn du schon den
Neo-Geo-Overdrive-Core benutzt, kannst du dein BIOS und deine Spielordner unverändert übernehmen.
[Cartridge-Spiele](#cartridge-spiele) erklärt, wie du den Namen jedes Ordners findest.

Für Discs, in `Assets/ngcd/common/`:

| Datei | Was es ist |
|---|---|
| `uni-bioscd.rom` | Das UniBIOS CD, genau 524.288 Bytes groß. Der Core lädt es über seinen Namen |
| `000-lo.lo` | Das LO-ROM |
| Ein Ordner pro Disc | Die `.cue`-Datei der Disc mit der zugehörigen `.bin` daneben, zum Beispiel `Metal Slug/Metal Slug.cue` und `Metal Slug.bin` |

Eine Disc muss aus einer CUE und einer BIN bestehen. Wie du andere Formate umwandelst, steht unter
[Disc-Images](#disc-images).

Beide Cores starten das UniBIOS. Sie können auch ein Original-BIOS benutzen: Lege die Datei neben das UniBIOS und wähle
sie im Eintrag BIOS unter Core Settings. Der Pocket merkt sich die Wahl für das nächste Mal, und Reset All to Defaults
kehrt zum UniBIOS zurück, sobald du den Core mit Quit verlässt und neu öffnest (Reset Core behält das geladene BIOS).
Der Core nimmt das BIOS so, wie es ist, das BIOS muss also zur eingestellten Konsole passen:

| Core | Einstellung | BIOS |
|---|---|---|
| Cartridge | AES/MVS an (MVS) | `sp-s2.sp1` |
| Cartridge | AES/MVS aus (AES) | `neo-epo.sp1` |
| CD | CD/CDZ aus | `top-sp1.bin` |
| CD | CD/CDZ an | `neocd.bin` |

Mit einem Original-BIOS wirkt Region im Cartridge-Core nicht, und `neocd.bin` bleibt bei geschützten Discs an der
Schutzprüfung stehen. Mit einem Original-BIOS ist nur geprüft, dass ein Spiel startet. Berichte sind willkommen.

## Ein Spiel starten

Cartridge-Core: Öffne am Pocket openFPGA, dann Neo Geo, und wähle ein Spiel aus der Liste. Der Core lädt das BIOS und die
ROMs des Spiels und startet es.

CD-Core: Öffne openFPGA, dann Neo Geo CD, dann NeoMillieCD. Der Core lädt das BIOS, und es zeigt seinen eigenen
Bildschirm. Öffne das Pocket-Menü, geh zu Core Settings und wähle beim Eintrag Disc die `.cue`-Datei der Disc. Das BIOS
findet die Disc und startet sie. Für einen Discwechsel wählst du auf dieselbe Weise eine andere `.cue`. Verlangt ein
Spiel eine andere Disc, nimm Lid Open im Menü.

> **Lade die `.cue` einer Disc, die mit dem NeoMillie Converter erstellt wurde.** Der Eintrag Disc zeigt nur `.cue`-Dateien
> an, und erst die `.cue` sorgt dafür, dass die Musik in allen Spielen richtig läuft. Liegt deine Disc noch nicht als
> `.cue` mit einer `.bin` vor, konvertiere sie zuerst mit dem NeoMillie Converter.

Zum Verlassen eines Cores öffnest du das Pocket-Menü und wählst Quit. Dabei schreibt der Pocket deine Spielstände auf die
SD-Karte, beende also jede Sitzung mit Quit.

## Steuerung

| Pocket | Neo Geo |
|---|---|
| Steuerkreuz | Joystick |
| A, B, X, Y | A, B, C, D |
| Start | Start |
| Select | Select an der Heimkonsole, und ein Münzeinwurf im Arcade-Modus |
| L | A und B zusammen, A, B und C zusammen, oder Turbo |
| R | C und D zusammen, A, B und C zusammen, oder Turbo |

Was L und R tun, stellst du unter [L/R Buttons](#lr-buttons) ein. Ein zweiter Controller am Dock ist Spieler 2.

## Das Menü des Cartridge-Cores

Öffne bei laufendem Spiel das Pocket-Menü und geh zu Core Settings. Der Pocket zeigt die Einträge des Cores in dieser
Reihenfolge, und dieser Abschnitt nummeriert sie genauso. Im Pocket ist das eine einzige Liste; die Gruppennamen stammen
aus diesem Handbuch.

![Das Menü des Cartridge-Cores mit dem Standardwert jedes Eintrags](img/menu-cart.svg)

Die meisten Einträge wirken sofort. Vier starten das Spiel neu, wenn du sie änderst: Reset Core, AES/MVS, Region
und CPU Overclock. Speichere vorher.

Der Pocket merkt sich alle Einträge für das nächste Mal. Nur MVS DIP, Memory Card Unplugged, Mute und ADPCM-A Channel
springen bei jedem Öffnen des Cores auf ihren Standardwert zurück.

### System

1. Reset Core. Startet die Konsole neu. Vorher schreibt der Core die Memory Card auf die SD-Karte, im MVS-Modus auch das
   Backup-RAM, damit ein Reset den Spielstand erhält.

2. AES/MVS. Eingeschaltet ist das die Arcade-Platine (MVS), ausgeschaltet die Heimkonsole (AES). Standard ist
   eingeschaltet. Das UniBIOS richtet sich automatisch nach diesem Eintrag, der Eintrag SYSTEM im Menü des UniBIOS hat
   hier also keine Wirkung. Im MVS-Modus wirft Select eine Münze ein, und das Spiel speichert seine Einstellungen und
   Highscores im Backup-RAM. Eine Änderung startet das Spiel neu.

3. Region. Japan, USA oder Europe, oder From the BIOS: Dann entscheidet die Einstellung im UniBIOS selbst. From the BIOS
   ist der Standardwert. Spiele wählen anhand der Region ihre Sprache, und manche blenden damit Blut ein oder aus. Das
   funktioniert nur mit dem UniBIOS: Ein Original-BIOS hat seine Region fest eingebaut, und dieser Eintrag ändert sie
   nicht. Eine Änderung startet das Spiel neu.

4. MVS DIP. Die DIP-Schalter der Arcade-Platine. Settings öffnet das Test- und Einstellungsmenü der Platine, mit Freeplay
   spielst du ohne Münzen, und Freeze hält das Spiel an, solange es eingeschaltet ist. Die Liste bietet auch jedes Paar
   und alle drei zusammen an. Wenn Settings nichts bewirkt, lass es eingeschaltet und benutze Reset Core.

5. Memory Card Unplugged. Die Konsole sieht dann keine Memory Card. Das hilft bei einem Spiel, das bei jedem Start nach
   der Karte fragt, wenn dich das stört.

6. CPU Overclock. Der Takt des Hauptprozessors der Konsole: 12 MHz wie beim Original, 16 MHz oder 24 MHz. Ein
   schnellerer Prozessor schafft pro Bild mehr Arbeit, deshalb werden Szenen, die auf einer echten Konsole einbrechen,
   weniger langsam. Das Tempo des Spiels richtet sich nach den 60 Bildern pro Sekunde des Bildschirms, und Ton und
   Bildtiming bleiben, wie sie sind. Eine Änderung startet das Spiel neu. Er ersetzt die CPU-Übertaktung des Neo Geo
   Overdrive-Cores: 24 MHz ist die Prozessorgeschwindigkeit von dessen Schalter, 16 MHz eine Zwischenstufe, und hier
   sind die originalen 12 MHz voreingestellt. Overdrive lässt den Prozessor zusätzlich direkt in den Videospeicher
   schreiben. Dieser Core belässt den Videochip der Konsole dazwischen und lässt den schnelleren Prozessor warten.
   Manche Spiele vertragen einen schnelleren Prozessor nicht: Pulstar verliert über 12 MHz den gesamten Ton, spiel es
   also mit 12 MHz.

### Video

7. PAL Output. Die Konsole gibt ihr Bild mit 50 Bildern pro Sekunde nach PAL-Norm aus, wie eine europäische Konsole.
   Ausgeschaltet, der Standard, sind es 60. Eingeschaltet laufen Spiele etwas langsamer. Das Bild behält seine 224 Zeilen.

8. 320/304 H Video Output. Eingeschaltet siehst du alle 320 Spalten, die die Konsole zeichnet. Ausgeschaltet, der
   Standard, siehst du die mittleren 304. Damit verschwinden die Randspalten, in denen viele Spiele Grafikmüll
   hinterlassen.

9. Video Scaler output. Das Seitenverhältnis des Bildes auf dem Bildschirm des Pocket: 19:15, 160:144, 4:3 oder 16:9.
   Standard ist 19:15. 16:9 ist für einen Fernseher am Dock gedacht.

10. Screen X Position. Verschiebt das Bild nach links oder rechts, von -32 bis 32 Pixel. Positive Werte verschieben es
    nach rechts.

11. Screen Y Position. Verschiebt das Bild nach oben oder unten, von -16 bis 16 Zeilen. Positive Werte verschieben es
    nach unten.

### Audio

12. Stereo Mix. Mischt den linken und den rechten Kanal: None, 25%, 50% oder 100%, was Mono entspricht. Manche Spiele
    legen einen Klang ganz auf eine Seite, was über Kopfhörer anstrengend ist. Etwas Mischung mildert das.

13. Mute. Schaltet eine oder mehrere der vier Quellen des Soundchips stumm: FM-Musik, die kurzen Samples (A), die langen
    Samples (B) und die Rechteckkanäle (PSG). Die Liste enthält jede Kombination.

14. ADPCM-A Channel. Die kurzen Samples laufen auf sechs Kanälen. Dieser Eintrag schaltet einen davon stumm oder lässt
    einen allein spielen (Solo).

Mit Mute und ADPCM-A Channel kannst du hören, wie ein Spiel seinen Sound zusammensetzt. Zum Spielen lässt du beide auf
None.

### Steuerung

<a id="lr-buttons"></a>

15. L/R Buttons. Legt fest, welche Tasten die Schultertasten drücken.

| Einstellung | L | R |
|---|---|---|
| A+B / C+D, der Standardwert | A und B | C und D |
| ABC / C+D | A, B und C | C und D |
| A+B / ABC | A und B | A, B und C |
| Turbo / C+D | Turbo | C und D |
| A+B / Turbo | A und B | Turbo |

Turbo / C+D und A+B / Turbo machen eine Schultertaste zur Turbotaste. Solange du sie hältst, wird jede von A, B, C und
D, die du ebenfalls hältst, immer wieder gedrückt und losgelassen, so schnell wie unter Turbo Rate eingestellt. Lässt du
die Turbotaste los, sind es wieder normale Tasten, und A allein gehalten lädt weiterhin einen Schuss auf. Turbo wirkt
nur auf die Tasten, die du hältst.

16. Turbo Rate. Wie schnell der Turbo drückt: 10, 15 oder 30 Mal pro Sekunde. 15 ist der Standardwert. Ein Spiel, das die
    Tasten nicht in jedem Bild abfragt, kann bei 30 Drücke verpassen; stell dafür eine langsamere Rate ein.

## Das Menü des CD-Cores

Anstelle von AES/MVS, MVS DIP und Memory Card Unplugged hat der CD-Core vier eigene Einträge: drei ganz oben und
Lid Open nach CPU Overclock. Die übrigen sind dieselben wie im Cartridge-Core und funktionieren genauso.

![Das Menü des CD-Cores mit dem Standardwert jedes Eintrags](img/menu-cd.svg)

Reset Core, CD/CDZ, Region, Fast Loading und CPU Overclock starten das Spiel neu. Danach startet das BIOS wieder, und die Disc bleibt
eingelegt. Der Pocket merkt sich alles außer Lid Open, Mute und ADPCM-A Channel.

1. Reset Core. Schreibt die Memory Card auf die SD-Karte und startet dann die Konsole neu.

2. CD/CDZ. Legt fest, welche Konsole der Core nachbildet. Ausgeschaltet, der Standard, ist es das erste Neo Geo CD, das
   Discs mit einfacher Geschwindigkeit liest. Eingeschaltet ist es das CDZ, das mit doppelter Geschwindigkeit liest und
   deshalb in etwa der halben Zeit lädt. Das UniBIOS richtet sich automatisch nach diesem Eintrag. Eine Änderung startet
   das Spiel neu.

3. Region. US, EU, JP oder AS (Asia). US ist der Standardwert. Diese Region meldet die Konsole selbst, und Spiele nutzen
   sie wie Region im Cartridge-Core. Eine Änderung startet das Spiel neu.

4. Fast Loading. Liest die Daten der Disc mit vierfacher Geschwindigkeit, egal ob CD/CDZ ein- oder ausgeschaltet ist.
   Musik von der Disc spielt weiter in normalem Tempo. Getestet ist der Eintrag nur mit dem UniBIOS: Wenn sich ein Spiel
   damit seltsam verhält, schalte ihn als Erstes aus. Standardmäßig ist er eingeschaltet. Um wie die Originalkonsole zu
   laden, schalte ihn aus: Die Disc wird dann bei ausgeschaltetem CD/CDZ mit einfacher Geschwindigkeit gelesen, wie beim
   ersten Neo Geo CD, und bei eingeschaltetem CD/CDZ mit doppelter, wie beim CDZ. Für die originale
   Prozessorgeschwindigkeit lass CPU Overclock auf 12 MHz (original). Eine Änderung startet das Spiel neu.

5. CPU Overclock. Wie im Cartridge-Core. Bei Discs verkürzt er außerdem die Ladezeiten etwas, weil der Prozessor einen Teil
   der Ladearbeit selbst erledigt. Manche Spiele vertragen ihn nicht: Pulstar verliert über 12 MHz seine Soundeffekte,
   spiel es also mit 12 MHz.

6. Lid Open. Der Deckel der Konsole, um bei laufendem Spiel die Disc zu wechseln. Schalte ihn an, wähle beim Eintrag Disc
   unter Core Settings die `.cue` der anderen Disc und schalte ihn wieder aus. Die Konsole sieht den Deckel auf- und
   zugehen wie bei einem echten Neo Geo CD, und das Laufwerk liest die neue Disc; was dann passiert, entscheiden BIOS und
   Spiel. Bei jedem Start des Cores ist er aus.

Die Einträge 7 bis 16 sind PAL Output, 320/304 H Video Output, Video Scaler output, Screen X Position, Screen Y Position,
Stereo Mix, Mute, ADPCM-A Channel, L/R Buttons und Turbo Rate, wie oben beschrieben. Bei Discs gibt es zwei Unterschiede: Stereo Mix
mischt auch die Musik der Disc, und Mute lässt diese Musik weiterspielen. Die Quelle B von Mute hat keine Wirkung, weil das
Neo Geo CD keine langen Samples hat.

## Cartridge-Spiele

Der Core liest jedes Spiel als Ordner mit entschlüsselten ROM-Dateien im Darksoft-Aufbau, in `Assets/ng/common/`. Es
sind dieselben Ordner, die der Neo-Geo-Overdrive-Core benutzt, und die entpackten Darksoft-Ordner, die der Neo-Geo-Core
von MiSTer annimmt. Die Dateien haben keine Endung:

| Datei | Inhalt |
|---|---|
| `prom` | Das Programm des 68000 |
| `prom1` | Der Rest des Programms, nur bei Spielen, die einen haben |
| `srom` | Die Textebene des Spiels |
| `m1rom` | Das Soundprogramm des Z80 |
| `vroma0` | Die Sound-Samples |
| `crom0` | Die Sprites |

### Der Name des Ordners

Jedes Spiel in der Liste des Cores ist eine JSON-Datei in `Assets/ng/uniplexed.NeoMillie/`, benannt nach dem Spiel. Ein
Klon-Set (eine andere Ausgabe, ein Bootleg oder ein Hack) liegt im Unterordner `_alternatives/`, den der Pocket als
Ordner zeigt.
Öffne sie in einem Texteditor: `data_path` ist der Name des Ordners, den das Spiel erwartet, und `data_slots` die Liste
der Dateien, die es lädt. Der Name ist der Kurzname des Sets, meist der von MAME:

| Spiel | Ordner |
|---|---|
| Metal Slug | `mslug` |
| Metal Slug X | `mslugx` |
| Metal Slug 3 | `mslug3` |
| The King of Fighters '98 | `kof98` |
| Garou - Mark of the Wolves | `garou` |

Die SD-Karte sieht dann so aus:

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0
        mslug3/
            prom  prom1  srom  m1rom  vroma0  crom0

Die Liste zeigt jedes Spiel, das der Core unterstützt, ob sein Ordner auf der Karte liegt oder nicht. Startest du ein
Spiel, dessen Ordner fehlt oder unvollständig ist, bricht der Pocket mit einem Fehler ab, der den Slot ohne Datei nennt:
`PROG` für `prom`, `PROG1` für `prom1`, `SROM` für `srom`, `MROM` für `m1rom`, `VROM` für `vroma0` und `CROM` für `crom0`.

### Nur deine Spiele anzeigen

Um nur die Spiele auf deiner Karte zu sehen,
starte `uniplexed-NeoMillie-games.py`, das das Zip des Cores ins Hauptverzeichnis der Karte legt. Es braucht Python 3.8
oder neuer (unter Windows heißt der Befehl eventuell `py` statt `python`). Im Hauptverzeichnis der Karte:

    python uniplexed-NeoMillie-games.py

Es verschiebt die JSON-Datei jedes Spiels, dem eine Datei fehlt, nach `uniplexed-NeoMillie-hidden/` im Hauptverzeichnis
der Karte und sagt, wie viele Spiele in der Liste bleiben. Starte es nach dem Hinzufügen von Spielen erneut: Spiele,
deren Dateien jetzt auf der Karte sind, kommen zurück. Eine neue Version des Cores, über die Karte entpackt, bringt die
ganze Liste zurück, also starte es auch nach einem Update erneut. Es verschiebt
auch die Memory Card eines Klon-Sets, die mit 0.6.1 oder früher gespeichert wurde, nach `_alternatives/`, wo der Pocket
sie jetzt sucht. Um wieder jedes Spiel anzuzeigen:

    python uniplexed-NeoMillie-games.py --all

### Was der Core liest und was vorher ein Werkzeug braucht

| Deine Spiele | So auf der Karte | Mit einem Werkzeug vorher | Warum |
|---|---|---|---|
| Darksoft-Ordner | Ja | Optional: das Spiele-Plugin oder der Konverter erstellt `.mlz`-Dateien, die weniger Platz brauchen | |
| Darksoft-`.zip`-Dateien | Nein | Der Konverter oder das Spiele-Plugin erstellt `.mlz`- oder `.neo`-Dateien | Der Core liest Dateien; der Inhalt eines Zips geht durch den Konverter |
| `.mlz` | Ja | Vom Konverter oder vom Spiele-Plugin erstellt | |
| `.neo` vom Konverter | Ja, mit den genauen Einstellungen der Spieleliste | | |
| `.neo` von anderen Werkzeugen | Ja, wenn entschlüsselt: Einstellungen aus dem Header der Datei | Optional: der Konverter oder das Spiele-Plugin ergänzt die Einstellungen der Spieleliste | Der Header unterscheidet die meisten Spiele, nicht alle (siehe unten) |
| MAME-`.zip`-Sets | Nein | Der Konverter, mit installiertem lithogen (siehe unten) | Jedes Set verteilt ein Spiel auf eigene Chip-Dateien, und viele sind verschlüsselt |
| Verschlüsselte `.neo`-Dateien | Nein | Keine: man beginnt mit dem MAME-Zip und lithogen | Zum Entschlüsseln braucht man eine ganze Region auf einmal, das geschieht einmal auf einem PC |
| Dateien für MiSTer oder eine NeoSD | | Der Konverter mit `--format neo`, aus einem der oben genannten | `.mlz` ist das eigene Format von NeoMillie |

### MAME-Sets

Der NeoMillie Converter nimmt MAME-Zips. Er liest sie mit [lithogen](https://github.com/carmiker/lithogen), einem
kostenlosen Werkzeug (BSD-Lizenz), das ein Set entschlüsselt und als eine `.neo`-Datei schreibt. Aus dieser Datei macht
der Konverter dann wie bei jedem anderen Spiel eine `.mlz`, eine `.neo` oder einen Darksoft-Ordner. lithogen installierst
du selbst, so wie chdman für CHD-Discs. Im Feld *Tools* auf dem Reiter Cartridges steht, wo der Konverter es gefunden
hat, oder dass es fehlt und wo du es bekommst, und mit *Locate…* wählst du es aus. Das Skript nimmt dafür
`--lithogen PFAD`:

    python cart_convert.py "Pfad/zum/MAME-Romset" ZIEL --lithogen Pfad/zu/lithogen

Ein Clone, der seinen Eltern-Zip braucht, etwa Puzzle De Pon! R!, findet ihn unter den Zips daneben.

Das Spiele-Plugin kann keine MAME-Zips umwandeln. pupdate und Pocket Sync führen ein Plugin in einer Sandbox aus, die
kein anderes Programm starten kann, und lithogen ist ein solches Programm. Verwende dafür den NeoMillie Converter.

Du kannst lithogen auch selbst ausführen und seine `.neo`-Dateien nach `Assets/ng/uniplexed.NeoMillie/` kopieren oder
mit dem Spiele-Plugin oder dem Konverter komprimieren:

    lithogen -o out/ "Pfad/zum/MAME-Romset"

lithogen 0.1.0 wurde mit 170 MAME-Zips getestet:

- 157 wurden zu `.neo`-Dateien, identisch mit denen anderer Werkzeuge für dieselben Spiele. Acht davon, auch verschlüsselte
  (The King of Fighters '97 und '99, Garou, Metal Slug und Metal Slug 5, SNK vs. Capcom, NAM-1975, Puzzle De Pon! R!),
  wurden auf dem Pocket getestet.
- 12 wurden übersprungen, weil lithogen diese Sets nicht kennt; die meisten sind Homebrew.
- Puzzle De Pon! R! braucht seinen Eltern-Zip, wenn du lithogen selbst ausführst, angegeben mit `-p`:
  `lithogen -p puzzledp.zip -o out/ puzzldpr.zip`.
- Super Bubble Pop kommt mit einem falschen Programm heraus und läuft nicht.

Fehler von lithogen meldest du dessen Autor.

### Eine Datei pro Spiel: `.mlz` und `.neo`

Ein Spiel kann aus einer einzigen Datei statt aus einem Ordner mit Chip-Dateien bestehen. Es gibt zwei Arten:

- `.neo`: das ganze Spiel in einer unkomprimierten Datei, im Aufbau, den MiSTer verwendet.
- `.mlz`: dasselbe Spiel, mit [MillieLZ](https://github.com/uniplexed/millielz) komprimiert. Es ist kleiner, und der Core
  entpackt es beim Laden.

Jede läuft allein mit der Datei. Spiele in Darksoft-Ordnern funktionieren weiter wie bisher. Der Pocket
lädt die Datei mit seinem Ladebalken, danach zeichnet der Core seinen eigenen Balken, während er das Spiel entpackt.

Du kannst im Menü des Cores ein anderes Spiel wählen.

Der Reiter Cartridges des NeoMillie Converter erzeugt diese Dateien. Er nimmt Darksoft-Ordner, Darksoft-Sets als `.zip`,
MAME-Zips (mit installiertem lithogen) sowie `.neo`- und `.mlz`-Dateien. *Add folder…* findet auch Spiele, die tiefer im
Ordner liegen: Ein Ordner mit `prom` und `crom0` zählt als ein Spiel, und die Suche endet dort. Der Reiter hat dieselben
Knöpfe und Optionen wie der Reiter Discs und eine Auswahl mehr, das Format:

- *Compressed (.mlz)*, die Voreinstellung;
- *One file (.neo)*;
- *Darksoft folder*, um eine `.neo` oder `.mlz` wieder in Chip-Dateien zurückzuwandeln.

Wähle bei eingeschaltetem *SD card layout* das Stammverzeichnis der SD-Karte. Eine `.mlz` oder `.neo` kommt nach
`Assets/ng/uniplexed.NeoMillie/`, ein Darksoft-Ordner nach `Assets/ng/common/<set>/`.

Eine Datei bekommt den Titel aus der Spieleliste, wenn das Spiel in der Liste steht, etwa
`Metal Slug - Super Vehicle-001`, und sonst den Namen des Ordners oder der Datei. Zeichen, die FAT und exFAT ablehnen,
werden zu Leerzeichen. Sind dann zwei Namen gleich, wird der Name des Sets in eckigen Klammern angehängt. Mit einem
Doppelklick auf einen Namen änderst du ihn.

Manche Spiele, zum Beispiel Metal Slug 5, brauchen eigene Einstellungen, um zu laufen. Der Konverter schreibt sie in die
Datei. Er erkennt ein Spiel an seinem Namen in der Liste und, wenn die Datei anders heißt, an der Katalognummer im ROM.
Steht in einer Zeile *done, not in the game list*, wurde das Spiel umgewandelt, hat aber keine Einstellungen bekommen. Es
läuft also nur, wenn es keine braucht.

Jede Datei wird unter einem vorläufigen Namen geschrieben, zurückgelesen, mit der Quelle verglichen und erst dann
umbenannt. Nach einem Fehler oder *Cancel* liegen am Ziel nur vollständige Dateien. Ein Spiel, das schon am Ziel liegt,
wird übersprungen, außer *Overwrite* ist eingeschaltet. Deine Dateien werden nur gelesen. Der Konverter hält immer nur
ein Spiel im Speicher, bis zu etwa 100 MB, und komprimiert dessen Teile parallel.

Das Skript macht dasselbe:

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]

MAME-Sets und verschlüsselte `.neo`-Dateien werden nicht gelesen (siehe [MAME-Sets](#mame-sets)). Bei einem
Darksoft-Ordner ist das Format `darksoft` und DEST der Ordner, der die Spiele enthält, auf der Karte `Assets/ng/common`.

### `.neo`-Dateien von anderen Werkzeugen

Eine `.neo`-Datei von einem anderen Werkzeug funktioniert unverändert. Kopiere sie nach `Assets/ng/uniplexed.NeoMillie/`
und wähle sie aus. Dafür müssen zwei Bedingungen erfüllt sein:

- Ihre Daten sind entschlüsselt, in der Form, die MiSTer und NeoSD verwenden. Eine Datei, die noch verschlüsselte Daten
  enthält, läuft nicht.
- Sie liegt innerhalb der Größen des Cores: 9 MB Programm, je 512 KB Fix- und Z80-ROM, 16 MB Sound (ADPCM-A und B
  zusammen) und 64 MB Grafik.

Auf dem Pocket wurden acht Dateien von lithogen getestet (aufgeführt unter [MAME-Sets](#mame-sets)) und drei aus
einem Geolith-Set (The King of Fighters 2000 und Metal Slug 3 ohne SMA sowie Ghost Pilots).

Der Core übernimmt die Kopierschutz-Einstellungen jedes Spiels aus dem Header der Datei (Katalognummer, Größen und Name),
wie MiSTer es tut. Er behandelt auch einige Dateien, die die Tabelle von MiSTer nicht kennt: Metal Slug 3 und The King of
Fighters 2000 in ihren Versionen ohne den SMA-Chip, das koreanische The King of Fighters '99 und das 9-MB-Set SVC Chaos
PCB. Hat der Header keine Katalognummer, liest der Core sie aus dem Programm.

Zwei Grenzen:

- Ein Hack, Bootleg oder Prototyp mit einem Kopierschutz, den der Header nicht erkennt, startet unter Umständen nicht.
- Fatal Fury 3, Real Bout Fatal Fury 2, The King of Fighters '96 AES, '97, '98 AES und 2001 AES sowie Ninja Combat haben
  auf dem echten Modul eine Grafik-Wartezeit, die der Header nicht angibt. Diese Dateien laufen deshalb ohne sie, wie auf
  MiSTer. The King of Fighters '97 lief auf einer Pocket so normal.

Der Konverter kann solchen Dateien die genauen Einstellungen der Spieleliste hinzufügen. Gib ihm den Namen des Sets:

    python cart_convert.py "game.neo" DEST --format neo --set kof97

Das Spiele-Plugin macht dasselbe, wenn es eine `.neo`-Datei komprimiert, die nach dem Set benannt ist, etwa `kof97.neo`.
lithogen schreibt diese Namen.

### Deine Dateien anderswo verwenden

Eine `.neo`-Datei vom Konverter oder von `cart_convert.py` hat denselben Aufbau wie andere `.neo`-Dateien. NeoMillie
speichert seine Einstellungen in einem Teil des Headers, den MiSTer nicht liest. Diese Dateien wurden nicht auf einem
MiSTer oder einer NeoSD getestet.

Eine `.mlz`-Datei liest nur NeoMillie, und das Spiele-Plugin schreibt `.mlz`-Dateien. Um Dateien für ein anderes Gerät zu
erstellen, verwende den Konverter oder das Skript mit `--format neo`. Beide wandeln eine `.mlz`-Datei auch wieder in eine
`.neo`-Datei um:

    python cart_convert.py "game.mlz" DEST --format neo

## Disc-Images

Der Core liest eine Disc als eine `.cue`, die auf eine einzige `.bin` oder `.mlcd` verweist, mit Spuren vom Typ
`MODE1/2352` und `AUDIO`. Eine rohe `.bin` mit einer einzigen Datenspur geht auch.

Alle anderen Formate wandelst du vorher im Reiter Discs des NeoMillie Converter um, der jedem
[Release](https://github.com/uniplexed/neomillie/releases) beiliegt. Der Reiter Cartridges für Spiele ist unter
[Eine Datei pro Spiel](#eine-datei-pro-spiel-mlz-und-neo) beschrieben. Der Konverter liest:

- eine `.cue` mit BIN-, ISO- oder WAV-Dateien, eine pro Spur oder gemeinsam genutzt, Big-Endian-Audio (`MOTOROLA`) oder
  Audio als MP3, OGG, FLAC, APE oder Opus;
- CloneCD (`.ccd` mit ihrer `.img`), Alcohol 120% (`.mds` mit ihrer `.mdf`, Version 1), Nero (`.nrg`) und DiscJuggler
  (`.cdi`, Versionen 2, 3 und 3.5);
- CHD (`.chd`).

Er liest deine Dateien, ohne sie zu verändern, und schreibt pro Disc einen Ordner mit einer CUE und einer BIN. Jede Disc
schreibt er zuerst unter einem vorläufigen Namen und benennt sie erst um, wenn sie vollständig ist. Deshalb erscheinen
am Ziel nur vollständige Discs. Eine Disc, die schon am Ziel liegt, überspringt er, außer du
lässt sie überschreiben. `MODE2`-Spuren und Discs mit mehr als einer Session lehnt er ab; Spiele für das Neo Geo CD
verwenden beides nicht.

Mit *Compressed* im Fenster oder `--mlcd` beim Skript wird eine Disc zu einer `.mlcd` statt einer BIN. Die drei
gemessenen Discs kamen auf die Hälfte bis zwei Drittel ihrer Größe. Die Musik und alles, was das Spiel von der
Disc liest, bleibt erhalten. Fast Loading funktioniert wie mit einer BIN. Der
Konverter schreibt zuerst die BIN, komprimiert sie, vergleicht die `.mlcd` Sektor für Sektor mit ihr und löscht sie dann.
Während eine Disc konvertiert wird, braucht das Ziel also Platz für beide. Nur der Core NeoMillieCD liest
`.mlcd`-Dateien: Behalte die BIN für andere Cores und Emulatoren.

Die Kompression ist [MillieLZ](https://github.com/uniplexed/millielz), die wir für FPGA-Cores auf der Pocket entwickelt haben.
Auch andere Cores können sie verwenden.

### Das Fenster

Lade die Zip-Datei für dein System herunter und entpacke sie:

| System | Datei |
|---|---|
| Windows x64 | `NeoMillie-Converter-windows-x64.zip` |
| macOS auf Apple Silicon | `NeoMillie-Converter-macos-arm64.zip` |
| Linux x64 | `NeoMillie-Converter-linux-x64.zip` |

Jedes Programm ist ein PyInstaller-Build und bringt einen eigenen Python-Interpreter mit, das Tcl/Tk-Toolkit, das das
Fenster zeichnet, und die Bibliotheken, die Python verwendet, etwa zlib. Das Linux-Programm
enthält zusätzlich die Bibliotheken X11, fontconfig und FreeType, die das Fenster braucht. Es läuft so, wie es
heruntergeladen wird, deshalb ist jedes Zip 7 bis 9 MB groß, die Skripte dagegen nur 56 KB. ffmpeg und chdman gibt es
separat, siehe [ffmpeg und chdman](#ffmpeg-und-chdman). Die Lizenzen von allem, was darin steckt, stehen in
`THIRD-PARTY-LICENSES.txt` in jedem Zip.

Die Programme sind unsigniert. Beim ersten Start fragt Windows SmartScreen nach: Wähle *More info* und dann
*Run anyway*. Unter macOS öffnest du die App einmal, schließt die Meldung, dass sie nicht überprüft werden kann, und
wählst dann in den Systemeinstellungen unter Datenschutz & Sicherheit *Open Anyway*. Intel-Macs nutzen
das Python-Skript weiter unten.

#### Schritt für Schritt

1. Öffne das Programm und wähle den Reiter *Discs*. Das Fenster ist zu Beginn leer. Der Reiter *Cartridges* hat dieselben
   Knöpfe und Optionen für Spiele.

   ![Das Fenster des Konverters, leer](img/converter-step1-empty.png)

2. Füge deine Discs hinzu. Mit *Add discs…* wählst du Image-Dateien aus (`.cue`, `.chd`, `.ccd`, `.mds`, `.nrg`,
   `.cdi`), mit *Add folder…* einen Ordner, in dem der Konverter jede Disc findet, auch in den Unterordnern. Jede Disc
   bekommt eine Zeile mit Name, Format und Status. Unter diesem Namen landen Ordner und Dateien der Disc auf der SD-Karte;
   mit einem Doppelklick änderst du ihn. *Remove* nimmt die ausgewählten Zeilen aus der Liste.
3. Wähle mit *Browse…*, wohin die Discs kommen. Ist *SD card layout* eingeschaltet, wählst du das Hauptverzeichnis der
   SD-Karte, und jede Disc landet in `Assets/ngcd/common/`, wo der Core sie sucht. Ist es ausgeschaltet, landen die Discs
   in dem Ordner, den du wählst. Eine Disc, die schon dort liegt, wird übersprungen, außer *Overwrite* ist eingeschaltet.
   *Compressed (.mlcd, NeoMillieCD core only)* schreibt eine `.mlcd` statt der BIN, wie oben beschrieben.

   ![Vier Discs hinzugefügt, die SD-Karte als Ziel, ein CHD, das chdman braucht](img/converter-step2-added.png)

4. Sieh dir die Statusspalte an. Eine Disc mit *needs chdman* oder *needs ffmpeg* wartet auf dieses Programm:
   Installiere es (siehe [ffmpeg und chdman](#ffmpeg-und-chdman)) oder drücke unter *Tools* neben dem Namen des
   Programms auf *Locate…* und wähle es aus.
   Die Disc wechselt dann auf *pending*.

   ![chdman gefunden: Alle Discs warten auf die Konvertierung](img/converter-step3-tools.png)

5. Drücke *Convert*. Der Balken *Disc* zeigt den Fortschritt der aktuellen Disc, *Total* den der ganzen Liste. *Cancel*
   bricht ab: Die Disc, die gerade konvertiert wird, wird ganz verworfen, und die
   schon fertigen Discs bleiben erhalten.

   ![Zwei Discs fertig, die dritte wird konvertiert](img/converter-step4-converting.png)

6. Wenn jede Zeile *done* zeigt, sind die Discs fertig: ein Ordner pro Disc, jeder mit einer `.cue` und einer `.bin` oder `.mlcd`.
   Stecke die SD-Karte in den Pocket und wähle in den Core Settings des CD-Cores beim Eintrag Disc die `.cue`-Datei der
   Disc. Schlägt eine Disc fehl, steht der Grund in ihrer Zeile; die anderen werden trotzdem konvertiert.

   ![Alle Discs fertig](img/converter-step5-done.png)

Das Fenster merkt sich das Ziel, ob *SD card layout* und *Compressed* eingeschaltet sind und wo ffmpeg und `chdman` liegen.

### Das Skript

`NeoMillie-Converter-python.zip` enthält denselben Konverter als Python-Skripte, für jedes System mit Python 3.8 oder
neuer:

    python cd_convert.py SOURCE... DEST [--name NAME] [--overwrite] [--mlcd]
    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]
    python converter_gui.py

SOURCE ist ein Disc-Image oder ein Ordner. Für die Ordnerstruktur des Cores ist DEST `<SD card>/Assets/ngcd/common`. Jede
Disc heißt wie ihr Image bis zur ersten Klammer, aus `Metal Slug (1996)(SNK)(Jp-US)[!]` wird also `Metal Slug`. Mit
`--name` legst du den Namen für eine Disc selbst fest. Unter Linux braucht das Fenster eventuell das Paket `python3-tk`
der Distribution.

### ffmpeg und chdman

Beide sind separate Downloads. Der Konverter sucht sie zuerst neben sich selbst und dann im PATH, und im Fenster kannst
du sie mit *Locate…* angeben.

| Gebraucht für | Windows | macOS | Debian und Ubuntu |
|---|---|---|---|
| Komprimiertes Audio: ffmpeg | `winget install Gyan.FFmpeg` | `brew install ffmpeg` | `sudo apt install ffmpeg` |
| CHD: chdman | `chdman.exe` aus [MAME](https://www.mamedev.org/) | `brew install rom-tools` | `sudo apt install mame-tools` |

## Ladezeiten und Geschwindigkeit

Drei Einstellungen ändern, wie lange eine Disc zum Laden braucht. Die Tabelle zeigt die Summe von sieben Ladevorgängen in
The King of Fighters '99, die der Core selbst auf einem Pocket gemessen hat.

| CD/CDZ | Fast Loading | CPU Overclock | Sieben Ladevorgänge |
|---|---|---|---|
| Aus | Aus | 12 MHz | 66,3 s |
| Ein | Aus | 12 MHz | 38,4 s |
| Aus | Ein | 12 MHz | 27,8 s |
| Ein | Ein | 12 MHz | 27,8 s |
| Ein | Ein | 16 MHz | 24,5 s |
| Ein | Ein | 24 MHz | 23,6 s |

Fast Loading ist standardmäßig eingeschaltet. Er spart am meisten Zeit. Für Ladezeiten wie
bei der Originalkonsole schalte ihn aus und wähle die Konsole mit CD/CDZ. Der CPU Overclock bringt beim Laden wenig, er ist
vor allem gegen Verlangsamungen in vollen Szenen da; 12 MHz ist das Original.

## Spielstände

| Core | Spielstand | Datei auf der SD-Karte |
|---|---|---|
| Cartridge | Memory Card, eine pro Spiel | `Saves/ng/uniplexed.NeoMillie/`, nach dem Spiel benannt, `.sav`; die eines Klon-Sets in `_alternatives/` |
| Cartridge, MVS-Modus | Backup-RAM: die Einstellungen der Platine, Highscores und Buchhaltung | `Saves/ng/common/backup.bak` |
| CD | Memory Card, eine für alle Discs | `Saves/ngcd/common/uni-bioscd.sav` |

Der Pocket schreibt diese Dateien, wenn du Quit wählst, wenn er in den Ruhezustand geht und wenn du ihn über sein Menü
ausschaltest. Der Core schreibt sie außerdem bei Reset Core. Bis dahin liegt ein Spielstand, den du im Spiel anlegst, nur
im Speicher der Konsole.

Spielstände des Neo-Geo-Overdrive-Cores lassen sich hier nicht laden, und einen Konverter dafür gibt es nicht.

### Save States

Beide Cores unterstützen die Save States der Pocket selbst. Wähle im Menü der Pocket Save State, um das Spiel genau
dort zu sichern, wo es steht, und Load State, um dorthin zurückzukehren. Der Stand trägt den Namen des Spiels; im
CD-Core den der Disc, die du im Eintrag Disc gewählt hast.

Beim Speichern und Laden eines Stands hält das Spiel an. Der Stand des CD-Cores ist in den getesteten Spielen
3 bis 3,6 MB groß, und das Speichern oder Laden dauert eine Weile; die Musik der Disc verstummt und kehrt danach
zurück. Der Stand des Cartridge-Cores ist viel kleiner. Mit 0.6.2 erstellte Stände lassen sich in 0.6.3 laden. Mit 0.6.1 erstellte lassen sich ab 0.6.2 nicht laden.

Ein Stand enthält den Inhalt der Konsole und lässt die Dateien auf der SD-Karte, wie sie sind: Lade ihn mit demselben
Spiel und im CD-Core mit derselben Disc. Der eigene Spielstand des Spiels wird wie oben beschrieben geschrieben.

## Dinge, die ein Spiel tut und die wie Fehler aussehen

Fatal Fury 3 auf CD macht den Bildschirm direkt nach dem ersten „Fight“ eines Kampfes fast eine Sekunde lang schwarz, und
am Ende einer Runde noch einmal kürzer. Das macht das Spiel selbst: Es schaltet das Bild ab, während der Prozessor ein
Viertelmegabyte kopiert, um die Stimmen des Ansagers gegen die der Kämpfer zu tauschen. Eine echte Konsole braucht dafür
genauso lange. Mit dem CPU Overclock auf 24 MHz sind das Kopieren und der schwarze Bildschirm kürzer.

Der Eintrag SYSTEM des UniBIOS zeigt einen Konsolentyp an und lässt dich ihn ändern; in diesen Cores kommt der
Konsolentyp bei Cartridges aus AES/MVS und bei Discs aus CD/CDZ.

Nach einer Änderung von AES/MVS, Region, CD/CDZ, Fast Loading oder CPU Overclock startet das Spiel neu, denn erst so wird die
Einstellung wirksam.

## Wenn etwas schiefgeht

| Was du siehst | Was du prüfen solltest |
|---|---|
| Das CD-BIOS meldet, dass keine Disc da ist | Die `.cue` nennt genau eine `.bin`, im selben Ordner und mit derselben Schreibweise. Ihre Spuren sind `MODE1/2352` oder `AUDIO`. Eine CUE mit `WAVE`-Dateien, mehreren `FILE`-Zeilen oder `MODE1/2048` braucht den [Konverter](#disc-images) |
| Eine Disc lädt nicht mehr weiter oder verhält sich mit Fast Loading auf Ein falsch | Schalte Fast Loading aus und versuche es noch einmal |
| Ein Cartridge-Spiel bricht mit einem Fehler zu einem Slot ohne Datei ab | Sein Ordner in `Assets/ng/common/` trägt den Namen, den die Liste erwartet, und enthält jede Datei, die unter [Cartridge-Spiele](#cartridge-spiele) genannt ist |
| Ein Cartridge-Spiel bleibt nach einem Wechsel im Menü mitten im Ladebalken stehen | Wähle Quit und öffne das Spiel erneut |
| Ein Spielstand ist weg | Der Core wurde ohne Quit verlassen. Siehe [Spielstände](#spielstände) |
| Region hat bei einem Cartridge keine Wirkung | Es braucht das UniBIOS |
| Das Bild ist links oder rechts abgeschnitten | Schalte 320/304 H Video Output ein oder verschiebe es mit Screen X Position |

Für alles andere eröffne ein Issue unter [github.com/uniplexed/neomillie](https://github.com/uniplexed/neomillie/issues)
und nenne Core, Version, BIOS, Spiel und Einstellungen.

Wie die Cores aufgebaut sind, steht in [architecture.md](architecture.md), auf Englisch.
