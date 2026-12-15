# Manuale utente di NeoMillie

[English](manual.md) | [Español](manual.es.md) | [Français](manual.fr.md) | [Deutsch](manual.de.md) | [Italiano](manual.it.md) | [日本語](manual.ja.md)

Per NeoMillie e NeoMillieCD 0.6.3 su Analogue Pocket.

NeoMillie fa girare i giochi Neo Geo su Analogue Pocket. È portato dall'RTL del Neo Geo del progetto MiSTer. Con
NeoMillie giochi ai titoli su cartuccia, come console domestica (AES) o come scheda arcade (MVS), e con NeoMillieCD ai
dischi del Neo Geo CD. Entrambi sono core openFPGA. BIOS, giochi e dischi li
procuri tu.

I nomi delle impostazioni compaiono qui in inglese, così come li mostra il Pocket.

## Indice

1. [Cosa ti serve](#cosa-ti-serve)
2. [Avviare un gioco](#avviare-un-gioco)
3. [Comandi](#comandi)
4. [Il menu del core per cartucce](#il-menu-del-core-per-cartucce)
5. [Il menu del core CD](#il-menu-del-core-cd)
6. [Giochi su cartuccia](#giochi-su-cartuccia)
7. [Immagini del disco](#immagini-del-disco)
8. [Tempi di caricamento e velocità](#tempi-di-caricamento-e-velocità)
9. [Salvataggi](#salvataggi)
10. [Cose che un gioco fa e sembrano difetti](#cose-che-un-gioco-fa-e-sembrano-difetti)
11. [Quando qualcosa va storto](#quando-qualcosa-va-storto)

## Cosa ti serve

Scarica i due zip da [Releases](https://github.com/uniplexed/neomillie/releases) e decomprimili entrambi nella radice
della scheda SD, unendo le cartelle. Poi aggiungi i tuoi file. Se non hai mai preparato un core Neo Geo, [Getting started](getting-started.md) va da una
scheda vuota a un gioco su cartuccia, in inglese.

Per i giochi su cartuccia, in `Assets/ng/common/`:

| File | Cos'è |
|---|---|
| `uni-bios_4_0.rom` | L'UniBIOS 4.0 |
| `000-lo.lo` | La ROM LO |
| `sfix.sfix` | Il livello di testo del BIOS |
| Una cartella per gioco | Le ROM del gioco con l'organizzazione Darksoft: `srom`, `prom`, `crom0`, `m1rom`, `vroma0`, e `prom1` se il gioco ce l'ha |

Ogni cartella di gioco deve avere il nome che la sua voce nell'elenco del core si aspetta. Se usi già il core Neo Geo
Overdrive, puoi usare qui il tuo BIOS e le tue cartelle dei giochi senza modifiche. [Giochi su
cartuccia](#giochi-su-cartuccia) spiega come trovare il nome di ogni cartella.

Per i dischi, in `Assets/ngcd/common/`:

| File | Cos'è |
|---|---|
| `uni-bioscd.rom` | L'UniBIOS CD, di esattamente 524.288 byte. Il core lo carica dal nome |
| `000-lo.lo` | La ROM LO |
| Una cartella per disco | Il `.cue` del disco con il suo `.bin` accanto, per esempio `Metal Slug/Metal Slug.cue` e `Metal Slug.bin` |

Un disco deve essere un CUE con un BIN. In [Immagini del disco](#immagini-del-disco) trovi come convertire gli altri
formati.

Entrambi i core avviano l'UniBIOS. Possono usare anche un BIOS originale: metti il suo file accanto all'UniBIOS e
sceglilo nella voce BIOS di Core Settings. Il Pocket ricorda la scelta per la volta successiva, e Reset All to Defaults
torna all'UniBIOS quando esci con Quit e riapri il core (Reset Core mantiene il BIOS già caricato). Il core usa il BIOS
così com'è, quindi il BIOS deve corrispondere alla console scelta nel menu:

| Core | Impostazione | BIOS |
|---|---|---|
| Cartucce | AES/MVS attivo (MVS) | `sp-s2.sp1` |
| Cartucce | AES/MVS disattivo (AES) | `neo-epo.sp1` |
| CD | CD/CDZ disattivo | `top-sp1.bin` |
| CD | CD/CDZ attivo | `neocd.bin` |

Con un BIOS originale Region non ha effetto nel core per cartucce, e `neocd.bin` si ferma al controllo di protezione dei
dischi protetti. Con un BIOS originale si è verificato solo che un gioco parte, quindi le segnalazioni sono benvenute.

## Avviare un gioco

Core per cartucce: sul Pocket apri openFPGA, poi Neo Geo, e scegli un gioco dall'elenco. Il core carica il BIOS e le ROM
del gioco e lo avvia.

Core CD: apri openFPGA, poi Neo Geo CD, poi NeoMillieCD. Il BIOS si carica e mostra la propria schermata. Apri il menu del
Pocket, vai in Core Settings e scegli il `.cue` del disco nella voce Disc. Il BIOS trova il disco e lo avvia. Per cambiare
disco, scegli un altro `.cue` allo stesso modo. Per un gioco che chiede un altro disco, usa Lid Open nel menu.

> **Carica il `.cue` di un disco fatto con il NeoMillie Converter.** La voce Disc mostra solo i file `.cue`, ed è il
> `.cue` che fa suonare correttamente la musica in tutti i giochi. Se il tuo disco non è già un `.cue` con un solo `.bin`,
> prima convertilo con il NeoMillie Converter.

Per uscire da un core, apri il menu del Pocket e scegli Quit. È allora che il Pocket scrive i tuoi salvataggi sulla
scheda SD, quindi chiudi ogni sessione con Quit.

## Comandi

| Pocket | Neo Geo |
|---|---|
| Croce direzionale | Joystick |
| A, B, X, Y | A, B, C, D |
| Start | Start |
| Select | Select sulla console domestica, e un gettone in modalità arcade |
| L | A e B insieme, A, B e C insieme, oppure turbo |
| R | C e D insieme, A, B e C insieme, oppure turbo |

Cosa fanno L e R lo scegli in [L/R Buttons](#lr-buttons). Un secondo controller collegato al Dock è il giocatore 2.

## Il menu del core per cartucce

Con un gioco in corso, apri il menu del Pocket e vai in Core Settings. Il Pocket elenca le voci del core in quest'ordine,
con la stessa numerazione usata in questa sezione. Sul Pocket è un'unica lista: i nomi dei gruppi sono
di questo manuale.

![Il menu del core per cartucce, con il valore predefinito di ogni voce](img/menu-cart.svg)

La maggior parte delle voci ha effetto subito. Quattro riavviano il gioco quando le cambi: Reset Core, AES/MVS, Region e
CPU Overclock. Salva prima.

Il Pocket ricorda ogni voce per la volta successiva, tranne MVS DIP, Memory Card Unplugged, Mute e ADPCM-A Channel, che
tornano al valore predefinito ogni volta che apri il core.

### Sistema

1. Reset Core. Riavvia la console. Prima di farlo, il core scrive la memory card sulla scheda SD, e in modalità MVS anche
   la RAM di backup, così un reset conserva il salvataggio.

2. AES/MVS. Con la voce attiva il core è la scheda arcade (MVS), con la voce disattivata è la console domestica (AES). Il
   valore predefinito è attivo. L'UniBIOS si adegua da solo a questa voce, quindi qui la voce SYSTEM del menu
   dell'UniBIOS non ha effetto. In modalità MVS Select inserisce un gettone e il gioco conserva impostazioni e record
   nella RAM di backup. Se la cambi, il gioco si riavvia.

3. Region. Japan, USA o Europe, oppure From the BIOS, che lascia decidere all'impostazione dell'UniBIOS. From the BIOS è
   il valore predefinito. I giochi usano la regione per scegliere la lingua, e alcuni per mostrare o nascondere il sangue.
   Funziona solo con l'UniBIOS: un BIOS originale ha la sua regione incorporata, e questa voce non la cambia.
   Cambiarla riavvia il gioco.

4. MVS DIP. I DIP switch della scheda arcade. Settings apre il menu di test e impostazioni della scheda, Freeplay permette
   di giocare senza gettoni e Freeze ferma il gioco finché è attivo. L'elenco offre anche ogni coppia e tutte e tre
   insieme. Se Settings non ha effetto, lascialo attivo e usa Reset Core.

5. Memory Card Unplugged. Fa in modo che la console non veda alcuna memory card. Serve con i giochi che a ogni avvio
   chiedono della card, se la domanda ti dà fastidio.

6. CPU Overclock. La velocità del processore principale della console: 12 MHz come l'originale, 16 MHz o 24 MHz. Un
   processore più veloce svolge più lavoro in ogni fotogramma, quindi le scene che rallentano su una console vera
   rallentano meno. Il ritmo del gioco segue i 60 fotogrammi al secondo dello schermo, e audio e tempi dell'immagine
   restano come sono. Se la cambi, il gioco si riavvia. Sostituisce l'overclock della CPU del core Neo Geo Overdrive: 24
   MHz è la velocità del processore della sua opzione, 16 MHz un passo intermedio, e qui il valore predefinito è il 12
   MHz originale. Overdrive lascia anche che il processore scriva direttamente nella memoria video. Questo core tiene in
   mezzo il chip video della console e fa aspettare il processore accelerato. Alcuni giochi non tollerano un processore
   più veloce: Pulstar perde tutto l'audio sopra i 12 MHz, quindi giocalo a 12 MHz.

### Video

7. PAL Output. Fa girare l'immagine della console a 50 fotogrammi al secondo, lo standard PAL, come una console europea.
   Con la voce disattivata, il valore predefinito, sono 60. Con la voce attiva i giochi vanno un po' più lenti.
   L'immagine mantiene le sue 224 linee.

8. 320/304 H Video Output. Con la voce attiva vedi tutte le 320 colonne che la console disegna. Disattivata, il valore
   predefinito, mostra le 304 centrali e così nasconde le colonne ai bordi, dove molti giochi lasciano residui grafici.

9. Video Scaler output. La forma dell'immagine sullo schermo del Pocket: 19:15, 160:144, 4:3 o 16:9. Il valore
   predefinito è 19:15. L'opzione 16:9 è pensata per un televisore collegato al Dock.

10. Screen X Position. Sposta l'immagine a sinistra o a destra, da -32 a 32 pixel. Un numero positivo la sposta a destra.

11. Screen Y Position. Sposta l'immagine in alto o in basso, da -16 a 16 linee. Un numero positivo la sposta in basso.

### Audio

12. Stereo Mix. Miscela i canali sinistro e destro: None, 25%, 50% o 100%, che è mono. Alcuni giochi mettono un suono
    tutto su un lato, cosa faticosa in cuffia. Un po' di miscelazione lo attenua.

13. Mute. Silenzia una o più delle quattro sorgenti del chip audio: la musica FM, i campioni brevi (A), i campioni lunghi
    (B) e i canali a onda quadra (PSG). L'elenco contiene tutte le combinazioni.

14. ADPCM-A Channel. I campioni brevi suonano su sei canali. Questa voce ne silenzia uno, oppure ne fa suonare uno da solo
    (Solo).

Con Mute e ADPCM-A Channel puoi ascoltare come un gioco compone il suo audio. Per giocare, lasciali entrambi su None.

### Comandi

<a id="lr-buttons"></a>

15. L/R Buttons. Stabilisce quali tasti premono i dorsali.

| Impostazione | L | R |
|---|---|---|
| A+B / C+D, il valore predefinito | A e B | C e D |
| ABC / C+D | A, B e C | C e D |
| A+B / ABC | A e B | A, B e C |
| Turbo / C+D | turbo | C e D |
| A+B / Turbo | A e B | turbo |

Turbo / C+D e A+B / Turbo rendono un dorsale un tasto turbo. Finché lo tieni premuto, ognuno fra A, B, C e D che tieni
premuto a sua volta viene premuto e rilasciato di continuo, alla velocità scelta in Turbo Rate. Quando lasci il tasto
turbo tornano tasti normali, quindi tenere premuto solo A carica ancora il colpo. Il turbo agisce solo sui tasti che
tieni premuti.

16. Turbo Rate. La velocità del turbo: 10, 15 o 30 pressioni al secondo. 15 è il valore predefinito. Un gioco che non legge
    i tasti a ogni fotogramma può perdere pressioni a 30; in quel caso scegli una velocità più bassa.

## Il menu del core CD

Al posto di AES/MVS, MVS DIP e Memory Card Unplugged, il core CD ha quattro voci proprie: tre in cima, e Lid
Open dopo CPU Overclock. Le altre sono le stesse del core per cartucce e funzionano allo stesso modo.

![Il menu del core CD, con il valore predefinito di ogni voce](img/menu-cd.svg)

Reset Core, CD/CDZ, Region, Fast Loading e CPU Overclock riavviano il gioco. Dopo il riavvio il BIOS riparte e il disco resta
inserito. Il Pocket ricorda tutto tranne Lid Open, Mute e ADPCM-A Channel.

1. Reset Core. Riavvia la console, dopo aver scritto la memory card sulla scheda SD.

2. CD/CDZ. Sceglie quale console è il core. Con la voce disattivata, il valore predefinito, è il primo Neo Geo CD, che
   legge il disco a velocità singola. Con la voce attiva è il CDZ, che legge a velocità doppia e quindi carica in circa
   metà del tempo. L'UniBIOS si adegua da solo a questa voce. Se la cambi, il gioco si riavvia.

3. Region. US, EU, JP o AS (Asia). US è il valore predefinito. È la regione che dichiara la console stessa, e i giochi la
   usano come la Region del core per cartucce. Cambiarla riavvia il gioco.

4. Fast Loading. Legge i dati del disco a quattro volte la velocità singola, con CD/CDZ attivo o no. La musica
   del disco continua a suonare a velocità normale. È provata solo con l'UniBIOS: se un gioco si
   comporta male con questa voce attiva, come prima cosa disattivala. È attiva per impostazione predefinita. Per
   caricare come la console originale, disattivala: il disco viene allora letto a velocità singola con CD/CDZ
   disattivo, come sul primo Neo Geo CD, e a velocità doppia con CD/CDZ attivo, come sul CDZ. Lascia CPU Overclock a
   12 MHz (original) per la velocità del processore della console. Se la cambi, il gioco si riavvia.

5. CPU Overclock. Come nel core per cartucce. Su un disco accorcia anche un po' i caricamenti, perché una parte del
   caricamento la svolge il processore stesso. Alcuni giochi non lo tollerano: Pulstar perde gli effetti sonori sopra i
   12 MHz, quindi giocalo a 12 MHz.

6. Lid Open. Il coperchio della console, per cambiare disco con un gioco in corso. Attivalo, scegli il `.cue` dell'altro
   disco nella voce Disc di Core Settings, poi disattivalo. La console vede il coperchio aprirsi e chiudersi, come un vero
   Neo Geo CD, e l'unità legge il nuovo disco; il resto dipende dal BIOS e dal gioco. È disattivo ogni volta che apri il
   core.

Le voci da 7 a 16 sono PAL Output, 320/304 H Video Output, Video Scaler output, Screen X Position, Screen Y Position,
Stereo Mix, Mute, ADPCM-A Channel, L/R Buttons e Turbo Rate, come descritto sopra. Con un disco ci sono due differenze:
Stereo Mix miscela anche la musica del disco, e Mute lascia suonare la musica. La sorgente B di Mute non ha effetto,
perché il Neo Geo CD non ha campioni lunghi.

## Giochi su cartuccia

Il core legge ogni gioco come una cartella di file ROM decifrati con l'organizzazione Darksoft, dentro
`Assets/ng/common/`. Sono le cartelle che usa il core Neo Geo Overdrive, e le cartelle Darksoft decompresse che accetta il
core Neo Geo di MiSTer. I file non hanno estensione:

| File | Cosa contiene |
|---|---|
| `prom` | Il programma del 68000 |
| `prom1` | Il resto del programma, solo nei giochi che ce l'hanno |
| `srom` | Il livello di testo del gioco |
| `m1rom` | Il programma audio dello Z80 |
| `vroma0` | I campioni audio |
| `crom0` | Gli sprite |

### Il nome della cartella

Ogni gioco dell'elenco del core è un file JSON in `Assets/ng/uniplexed.NeoMillie/`, con il nome del gioco. Un set
clone (un'altra edizione, un bootleg o un hack) è nella sua cartella `_alternatives/`, che la Pocket mostra come una
cartella. Aprilo con
un editor di testo: `data_path` è il nome della cartella che il gioco si aspetta, e `data_slots` l'elenco dei file che
carica. Il nome è quello breve del set, di solito quello di MAME:

| Gioco | Cartella |
|---|---|
| Metal Slug | `mslug` |
| Metal Slug X | `mslugx` |
| Metal Slug 3 | `mslug3` |
| The King of Fighters '98 | `kof98` |
| Garou - Mark of the Wolves | `garou` |

La scheda SD diventa così:

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0
        mslug3/
            prom  prom1  srom  m1rom  vroma0  crom0

L'elenco mostra tutti i giochi che il core supporta, che la loro cartella sia sulla scheda o no. Se avvii un gioco con la
cartella mancante o incompleta, la Pocket si ferma con un errore che nomina lo slot senza file: `PROG` per `prom`,
`PROG1` per `prom1`, `SROM` per `srom`, `MROM` per `m1rom`, `VROM` per `vroma0` e `CROM` per `crom0`.

### Vedere solo i tuoi giochi

Per vedere solo i giochi sulla tua scheda, esegui
`uniplexed-NeoMillie-games.py`, che lo zip del core mette nella radice della scheda. Serve Python 3.8 o successivo (su
Windows il comando può essere `py` invece di `python`). Dalla radice della scheda:

    python uniplexed-NeoMillie-games.py

Sposta il JSON di ogni gioco a cui manca un file in `uniplexed-NeoMillie-hidden/`, nella radice della scheda, e dice
quanti giochi restano nell'elenco. Eseguilo di nuovo dopo aver aggiunto dei giochi: quelli i cui file ora sono sulla
scheda tornano nell'elenco. Una nuova versione del core decompressa sulla scheda riporta l'elenco completo, quindi
eseguilo di nuovo anche dopo un aggiornamento. Sposta anche in `_alternatives/` la memory card di un set clone
salvata con la 0.6.1 o precedenti, dove ora la Pocket la cerca. Per vedere di nuovo tutti i giochi:

    python uniplexed-NeoMillie-games.py --all

### Cosa legge il core e cosa richiede prima uno strumento

| I tuoi giochi | Sulla scheda così come sono | Con uno strumento prima | Perché |
|---|---|---|---|
| Cartelle Darksoft | Sì | Facoltativo: il plugin dei giochi o il convertitore crea file `.mlz`, che occupano meno spazio | |
| File `.zip` Darksoft | No | Il convertitore o il plugin dei giochi crea file `.mlz` o `.neo` | Il core legge file; il contenuto di uno zip passa dal convertitore |
| `.mlz` | Sì | Creato dal convertitore o dal plugin dei giochi | |
| `.neo` creato dal convertitore | Sì, con le impostazioni esatte della lista dei giochi | | |
| `.neo` di altri strumenti | Sì, se decifrato: impostazioni dall'intestazione del file | Facoltativo: il convertitore o il plugin dei giochi aggiunge le impostazioni della lista | L'intestazione distingue la maggior parte dei giochi, non tutti (vedi sotto) |
| Set `.zip` di MAME | No | Il convertitore, con lithogen installato (vedi sotto) | Ogni set divide un gioco in file di chip propri, e molti sono cifrati |
| File `.neo` cifrati | No | Nessuno: si parte dallo zip di MAME con lithogen | Decifrare richiede un'intera regione alla volta, fatto una volta su un PC |
| File per MiSTer o una NeoSD | | Il convertitore con `--format neo`, da uno dei precedenti | `.mlz` è il formato proprio di NeoMillie |

### Set MAME

NeoMillie Converter accetta gli zip di MAME. Li legge con [lithogen](https://github.com/carmiker/lithogen), uno strumento
gratuito (licenza BSD) che decifra un set e lo scrive come un unico file `.neo`; poi trasforma quel file in un `.mlz`, un
`.neo` o una cartella Darksoft, come fa con qualsiasi altro gioco. lithogen lo installi tu, come chdman per i dischi CHD.
Il riquadro *Tools* della scheda Cartridges mostra dove il convertitore lo ha trovato, oppure dice che manca e dove
scaricarlo, e *Locate…* ti lascia sceglierlo. Lo script accetta `--lithogen PATH` per lo stesso scopo:

    python cart_convert.py "percorso/del/romset MAME" DEST --lithogen percorso/di/lithogen

Un clone che ha bisogno dello zip padre, come Puzzle De Pon! R!, lo trova tra gli zip che gli stanno accanto.

Il plugin dei giochi non può convertire gli zip di MAME. pupdate e Pocket Sync eseguono un plugin in una sandbox che non
può avviare un altro programma, e lithogen è un altro programma. Per questi zip usa NeoMillie Converter.

Puoi anche eseguire lithogen da solo e copiare i suoi file `.neo` in `Assets/ng/uniplexed.NeoMillie/`, oppure comprimerli
con il plugin dei giochi o con il convertitore:

    lithogen -o out/ "percorso/del/romset MAME"

La versione 0.1.0 di lithogen è stata provata su 170 zip di MAME:

- 157 sono diventati file `.neo`, identici a quelli di altri strumenti per gli stessi giochi. Otto di questi, anche cifrati
  (The King of Fighters '97 e '99, Garou, Metal Slug e Metal Slug 5, SNK vs. Capcom, NAM-1975, Puzzle De Pon! R!), sono stati
  provati sulla Pocket.
- 12 sono stati saltati perché lithogen non conosce quei set, per la maggior parte homebrew.
- Puzzle De Pon! R! ha bisogno dello zip padre, indicato con `-p`, quando esegui lithogen da solo:
  `lithogen -p puzzledp.zip -o out/ puzzldpr.zip`.
- Super Bubble Pop esce con un programma sbagliato e non parte.

Segnala i difetti di lithogen al suo autore.

### Un file per gioco: `.mlz` e `.neo`

Un gioco può essere un solo file invece di una cartella di file di chip. Ne esistono due tipi:

- `.neo`: tutto il gioco in un file non compresso, con la struttura che usa MiSTer.
- `.mlz`: lo stesso gioco compresso con [MillieLZ](https://github.com/uniplexed/millielz). È più piccolo, e il core lo
  decomprime mentre lo carica.

Ciascuno funziona con il solo file. I giochi nelle cartelle Darksoft continuano a funzionare come prima. La Pocket
carica il file con la sua barra di caricamento, poi il core disegna la propria mentre decomprime il gioco.

Puoi scegliere un altro gioco dal menu del core.

La scheda Cartridges del NeoMillie Converter li crea. Accetta cartelle Darksoft, set Darksoft in `.zip`, zip di MAME
(con lithogen installato), file `.neo` e `.mlz`. *Add folder…* trova anche i giochi più in basso nella cartella: una
cartella con `prom` e `crom0` conta come un gioco e la ricerca si ferma lì. La scheda ha gli stessi pulsanti e le stesse
opzioni della scheda Discs, e una scelta in più, il formato:

- *Compressed (.mlz)*, quello predefinito;
- *One file (.neo)*;
- *Darksoft folder*, per riportare un `.neo` o un `.mlz` a file di chip.

Con *SD card layout* attivo, scegli la radice della scheda SD. Un `.mlz` o un `.neo` va in
`Assets/ng/uniplexed.NeoMillie/`, e una cartella Darksoft in `Assets/ng/common/<set>/`.

Il nome di un file è il titolo dell'elenco dei giochi quando il gioco è nell'elenco, per esempio
`Metal Slug - Super Vehicle-001`, e il nome della cartella o del file quando non c'è. I caratteri che FAT ed exFAT
rifiutano diventano spazi. Se a quel punto due nomi sono uguali, il nome del set viene aggiunto tra parentesi quadre. Fai
doppio clic su un nome per cambiarlo.

Alcuni giochi, come Metal Slug 5, hanno bisogno di impostazioni proprie per funzionare. Il convertitore le mette nel
file. Riconosce un gioco dal nome nell'elenco e, se il file si chiama in un altro modo, dal numero di catalogo contenuto
nella ROM. Quando una riga dice *done, not in the game list*, il gioco è stato convertito ma non ha ricevuto
impostazioni, quindi funziona solo se non ne ha bisogno.

Ogni file viene scritto con un nome temporaneo, riletto e confrontato con l'originale, e solo allora rinominato. Dopo un
errore o *Cancel* la destinazione contiene solo file completi. Un gioco già presente nella destinazione viene saltato, a
meno che *Overwrite* non sia attivo. I tuoi file vengono solo letti. Il convertitore tiene in memoria un gioco alla
volta, fino a circa 100 MB, e ne comprime le parti in parallelo.

Lo script fa lo stesso:

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]

I set MAME e i `.neo` cifrati non vengono letti (vedi [Set MAME](#set-mame)). Per una cartella Darksoft il formato è
`darksoft` e DEST è la cartella che contiene i giochi, `Assets/ng/common` sulla scheda.

### File `.neo` da altri strumenti

Un `.neo` creato da un altro strumento funziona così com'è. Copialo in `Assets/ng/uniplexed.NeoMillie/` e sceglilo. Deve
rispettare due condizioni:

- I suoi dati sono decifrati, nella forma che usano MiSTer e NeoSD. Un file che contiene ancora dati cifrati non parte.
- Rientra nelle dimensioni del core: 9 MB di programma, 512 KB ciascuna per la ROM fix e per la ROM dello Z80, 16 MB di
  suono (ADPCM-A e B insieme) e 64 MB di grafica.

Sulla Pocket sono stati provati otto file creati con lithogen (elencati in [Set MAME](#set-mame)) e tre da un set Geolith
(The King of Fighters 2000 e Metal Slug 3 senza SMA, e Ghost Pilots).

Il core prende le impostazioni di protezione di ogni gioco dall'intestazione del file (il numero di catalogo, le dimensioni
e il nome), come fa MiSTer. Gestisce anche alcuni file che la tabella di MiSTer non include: Metal Slug 3 e The King of
Fighters 2000 nelle versioni senza il chip SMA, The King of Fighters '99 coreano e il set SVC Chaos PCB da 9 MB. Quando
l'intestazione non ha il numero di catalogo, il core lo legge dal programma.

Due limiti:

- Un hack, un bootleg o un prototipo con una protezione che l'intestazione non riconosce potrebbe non partire.
- Fatal Fury 3, Real Bout Fatal Fury 2, The King of Fighters '96 AES, '97, '98 AES e 2001 AES, e Ninja Combat hanno sulla
  cartuccia vera un'attesa per la grafica che l'intestazione non indica, quindi questi file girano senza, come su MiSTer.
  The King of Fighters '97 su una Pocket ha funzionato normalmente così.

Il convertitore può aggiungere a un file del genere le impostazioni esatte della lista dei giochi. Dagli il nome del set:

    python cart_convert.py "game.neo" DEST --format neo --set kof97

Il plugin dei giochi fa lo stesso quando comprime un `.neo` con il nome del set, come `kof97.neo`. lithogen scrive
questi nomi.

### Usare i tuoi file altrove

Un `.neo` creato dal convertitore o da `cart_convert.py` ha la stessa struttura degli altri file `.neo`. NeoMillie tiene le
sue impostazioni in una parte dell'intestazione che MiSTer non legge. Questi file non sono stati provati su un MiSTer o su una
NeoSD.

Un `.mlz` è letto solo da NeoMillie, e il plugin dei giochi scrive file `.mlz`. Per creare file per un altro dispositivo,
usa il convertitore o lo script con `--format neo`. Entrambi riportano anche un `.mlz` a `.neo`:

    python cart_convert.py "game.mlz" DEST --format neo

## Immagini del disco

Il core legge un disco come un `.cue` che rimanda a un solo `.bin` o `.mlcd`, con tracce di tipo `MODE1/2352` e `AUDIO`.

Ogni altro formato lo converti prima con la scheda Discs del NeoMillie Converter, allegato a ogni
[release](https://github.com/uniplexed/neomillie/releases). La scheda Cartridges, per i giochi, è descritta in
[Un file per gioco](#un-file-per-gioco-mlz-e-neo). Il convertitore legge:

- un `.cue` con file BIN, ISO o WAV, uno per traccia o condivisi, audio big-endian (`MOTOROLA`), o audio MP3, OGG, FLAC,
  APE o Opus;
- CloneCD (`.ccd` con il suo `.img`), Alcohol 120% (`.mds` con il suo `.mdf`, versione 1), Nero (`.nrg`) e DiscJuggler
  (`.cdi`, versioni 2, 3 e 3.5);
- CHD (`.chd`).

Legge i tuoi file senza modificarli e scrive una cartella per disco con un CUE e un BIN. Scrive ogni disco con un nome
temporaneo e lo rinomina solo quando è completo, quindi nella destinazione compaiono solo dischi completi. Salta un
disco già presente nella destinazione, a meno che tu non chieda di sovrascriverlo. Rifiuta le tracce `MODE2` e i dischi
con più di una sessione, che i giochi Neo Geo CD non usano.

Con *Compressed* nella finestra, o `--mlcd` per lo script, un disco diventa un solo `.mlcd` al posto del BIN. I tre dischi
misurati sono scesi tra la metà e i due terzi della loro dimensione. Si conserva tutto ciò che il gioco legge,
musica compresa. Fast Loading funziona come con un BIN. Il
convertitore scrive prima il BIN, lo comprime, confronta il `.mlcd` con esso settore per settore e poi lo cancella, quindi
la destinazione deve avere spazio per entrambi mentre converte un disco. Solo il core NeoMillieCD legge i `.mlcd`: tieni
il BIN per altri core ed emulatori.

La compressione è [MillieLZ](https://github.com/uniplexed/millielz), che abbiamo creato per i core FPGA sulla Pocket. Anche altri core
possono usarla.

### La finestra

Scarica lo zip per il tuo sistema e decomprimilo:

| Sistema | File |
|---|---|
| Windows x64 | `NeoMillie-Converter-windows-x64.zip` |
| macOS su Apple Silicon | `NeoMillie-Converter-macos-arm64.zip` |
| Linux x64 | `NeoMillie-Converter-linux-x64.zip` |

Ogni programma è una build PyInstaller che contiene un proprio interprete Python, il toolkit Tcl/Tk che
disegna la finestra e le librerie che usa Python, come zlib. Quello per Linux contiene anche le
librerie X11, fontconfig e FreeType che servono alla finestra. Si usa così com'è scaricato, ed è per questo
che ogni zip pesa tra 7 e 9 MB, contro i 56 KB degli script. ffmpeg e chdman si scaricano a parte: vedi [ffmpeg e
chdman](#ffmpeg-e-chdman). Le licenze di tutto ciò che contengono sono in `THIRD-PARTY-LICENSES.txt`, dentro ogni zip.

I programmi sono privi di firma. La prima volta Windows SmartScreen chiede conferma: scegli *More info*, poi *Run anyway*.
Su macOS, apri l'app una volta, chiudi il messaggio che dice che non può essere verificata, poi in Impostazioni di
Sistema, Privacy e sicurezza, scegli *Open Anyway*. I Mac Intel usano lo script qui sotto con
Python.

#### Passo per passo

1. Apri il programma e scegli la scheda *Discs*. All'inizio la finestra è vuota. La scheda *Cartridges* ha gli stessi
   pulsanti e le stesse opzioni per i giochi.

   ![La finestra del convertitore, vuota](img/converter-step1-empty.png)

2. Aggiungi i tuoi dischi. Con *Add discs…* scegli file immagine (`.cue`, `.chd`, `.ccd`, `.mds`, `.nrg`, `.cdi`); con
   *Add folder…* scegli una cartella e il convertitore trova tutti i dischi al suo interno e nelle sottocartelle. Ogni
   disco occupa una riga con nome, formato e stato. Il nome è quello che avranno la cartella e i file del disco sulla
   scheda SD: fai doppio clic per cambiarlo. *Remove* toglie dall'elenco le righe selezionate.
3. Scegli dove vanno i dischi con *Browse…*. Con *SD card layout* attivo, scegli la radice della scheda SD e ogni disco
   va in `Assets/ngcd/common/`, dove il core lo cerca. Con l'opzione disattivata, i dischi vanno nella cartella che
   scegli. Un disco già presente viene saltato, a meno che *Overwrite* non sia attivo.
   *Compressed (.mlcd, NeoMillieCD core only)* scrive un `.mlcd` al posto del BIN, come descritto sopra.

   ![Quattro dischi aggiunti, la scheda SD come destinazione, un CHD che ha bisogno di chdman](img/converter-step2-added.png)

4. Guarda la colonna dello stato. Un disco che indica *needs chdman* o *needs ffmpeg* aspetta quel programma: installalo
   (vedi [ffmpeg e chdman](#ffmpeg-e-chdman)) oppure premi *Locate…* accanto al nome del programma, sotto *Tools*, e sceglilo. Il disco passa a
   *pending*.

   ![chdman trovato: tutti i dischi sono in attesa](img/converter-step3-tools.png)

5. Premi *Convert*. La barra *Disc* segue il disco in conversione, e *Total* l'intero elenco. *Cancel* interrompe: il
   disco in conversione viene scartato per intero, e i dischi già finiti restano.

   ![Due dischi finiti, il terzo in conversione](img/converter-step4-converting.png)

6. Quando ogni riga indica *done*, i dischi sono pronti: una cartella per disco, ognuna con un `.cue` e un `.bin` o un `.mlcd`.
   Inserisci la scheda SD nel Pocket e, in Core Settings del core CD, scegli il `.cue` del disco nella voce Disc. Se un
   disco non riesce, la sua riga ne indica il motivo; gli altri vengono convertiti comunque.

   ![Tutti i dischi finiti](img/converter-step5-done.png)

La finestra ricorda la destinazione, se *SD card layout* e *Compressed* sono attivi e dove si trovano ffmpeg e `chdman`.

### Lo script

`NeoMillie-Converter-python.zip` contiene lo stesso convertitore come script Python, per qualunque sistema con Python
3.8 o successivo:

    python cd_convert.py SOURCE... DEST [--name NAME] [--overwrite] [--mlcd]
    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]
    python converter_gui.py

SOURCE è un'immagine del disco o una cartella. Per la struttura del core, DEST è `<SD card>/Assets/ngcd/common`. Ogni
disco prende il nome dell'immagine fino alla prima parentesi, quindi `Metal Slug (1996)(SNK)(Jp-US)[!]` diventa
`Metal Slug`; `--name` lo imposta per un disco. Su Linux la finestra può richiedere il pacchetto `python3-tk` della
distribuzione.

### ffmpeg e chdman

Entrambi si scaricano a parte. Il convertitore li cerca prima accanto a sé e poi nel PATH, e nella finestra puoi
indicarli con *Locate…*.

| Serve per | Windows | macOS | Debian e Ubuntu |
|---|---|---|---|
| Audio compresso: ffmpeg | `winget install Gyan.FFmpeg` | `brew install ffmpeg` | `sudo apt install ffmpeg` |
| CHD: chdman | `chdman.exe` da [MAME](https://www.mamedev.org/) | `brew install rom-tools` | `sudo apt install mame-tools` |

## Tempi di caricamento e velocità

Tre impostazioni cambiano il tempo che un disco impiega a caricarsi. La tabella riporta la somma di sette caricamenti di
The King of Fighters '99, cronometrati dal core stesso su un Pocket.

| CD/CDZ | Fast Loading | CPU Overclock | Sette caricamenti |
|---|---|---|---|
| Off | Off | 12 MHz | 66,3 s |
| On | Off | 12 MHz | 38,4 s |
| Off | On | 12 MHz | 27,8 s |
| On | On | 12 MHz | 27,8 s |
| On | On | 16 MHz | 24,5 s |
| On | On | 24 MHz | 23,6 s |

Fast Loading è attivo per impostazione predefinita. Fa risparmiare più tempo. Per caricamenti come
sulla console originale, disattivalo e scegli la console con CD/CDZ. Il CPU Overclock accorcia di poco i caricamenti; serve
soprattutto contro i rallentamenti nelle scene affollate, e 12 MHz è il valore originale.

## Salvataggi

| Core | Salvataggio | File sulla scheda SD |
|---|---|---|
| Cartucce | Memory card, una per gioco | `Saves/ng/uniplexed.NeoMillie/`, col nome del gioco, `.sav`; quella di un set clone nella sua `_alternatives/` |
| Cartucce, modalità MVS | RAM di backup: le impostazioni della scheda, i record e la contabilità | `Saves/ng/common/backup.bak` |
| CD | Memory card, una per tutti i dischi | `Saves/ngcd/common/uni-bioscd.sav` |

Il Pocket scrive questi file quando scegli Quit, quando va in sospensione e quando lo spegni dal suo menu. Il core li scrive
anche con Reset Core. Fino ad allora, un salvataggio fatto nel gioco resta solo nella memoria della console.

I salvataggi del core Neo Geo Overdrive non si caricano in questo core, e non esiste un convertitore.

### Save state

Entrambi i core supportano i save state propri della Pocket. Scegli Save State nel menu della Pocket per conservare il
gioco esattamente dov'è, e Load State per tornarci. Lo stato prende il nome del gioco; nel core CD, quello del disco
scelto nella voce Disc.

Mentre uno stato viene salvato o caricato il gioco si ferma. Lo stato del core CD pesa da 3 a 3,6 MB nei giochi
provati, e salvarlo o caricarlo richiede un po' di tempo; la musica del disco tace per poi riprendere. Lo stato
del core per cartucce è molto più piccolo. Gli stati creati con la 0.6.2 si caricano nella 0.6.3. Quelli creati con la 0.6.1 non si caricano dalla 0.6.2 in poi.

Uno stato contiene il contenuto della console e lascia com'erano i file della scheda SD: caricalo con lo stesso gioco e,
nel core CD, con lo stesso disco. Il salvataggio proprio del gioco viene scritto come descritto sopra.

## Cose che un gioco fa e sembrano difetti

Fatal Fury 3 su CD oscura lo schermo per quasi un secondo subito dopo il primo "Fight" di un incontro, e di nuovo, per
meno tempo, alla fine di un round. Lo fa il gioco stesso: spegne l'immagine mentre il processore copia un quarto di
megabyte per sostituire le voci dello speaker con quelle dei combattenti. Una console vera impiega lo stesso tempo. Con il
CPU Overclock a 24 MHz la copia, e lo schermo nero, durano meno.

La voce SYSTEM dell'UniBIOS mostra un tipo di console e permette di cambiarlo; in questi core il tipo di console viene da
AES/MVS per le cartucce e da CD/CDZ per i dischi.

Dopo aver cambiato AES/MVS, Region, CD/CDZ, Fast Loading o il CPU Overclock il gioco si riavvia, perché è così che l'impostazione entra
in vigore.

## Quando qualcosa va storto

| Cosa vedi | Cosa controllare |
|---|---|
| Il BIOS CD dice che non c'è il disco | Il `.cue` nomina esattamente un `.bin`, nella stessa cartella e con la stessa grafia. Le sue tracce sono `MODE1/2352` o `AUDIO`. Un CUE con file `WAVE`, più righe `FILE` o `MODE1/2048` richiede il [convertitore](#immagini-del-disco) |
| Un disco smette di caricarsi o si comporta male con Fast Loading attivo | Disattiva Fast Loading e riprova |
| Un gioco su cartuccia si ferma con un errore di slot senza file | La sua cartella in `Assets/ng/common/` ha il nome che l'elenco si aspetta, e contiene tutti i file indicati in [Giochi su cartuccia](#giochi-su-cartuccia) |
| Un gioco su cartuccia si ferma a metà della barra di caricamento dopo un cambio dal menu | Scegli Quit e riapri il gioco |
| Un salvataggio è sparito | Il core è stato lasciato senza Quit. Vedi [Salvataggi](#salvataggi) |
| Region non ha effetto su una cartuccia | Serve l'UniBIOS |
| L'immagine è tagliata a sinistra o a destra | Attiva 320/304 H Video Output, oppure spostala con Screen X Position |

Per qualunque altra cosa, apri una segnalazione su [github.com/uniplexed/neomillie](https://github.com/uniplexed/neomillie/issues)
e indica core, versione, BIOS, gioco e impostazioni.

Come sono costruiti i core è spiegato in [architecture.md](architecture.md), in inglese.
