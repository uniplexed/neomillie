# Manuel d'utilisation de NeoMillie

[English](manual.md) | [Español](manual.es.md) | [Français](manual.fr.md) | [Deutsch](manual.de.md) | [Italiano](manual.it.md) | [日本語](manual.ja.md)

Pour NeoMillie et NeoMillieCD 0.6.3 sur l'Analogue Pocket.

NeoMillie permet de jouer aux jeux Neo Geo sur l'Analogue Pocket. Il est porté depuis le RTL Neo Geo du projet
MiSTer. NeoMillie fait tourner les jeux sur cartouche comme une console de salon (AES) ou une borne
d'arcade (MVS), et NeoMillieCD les disques Neo Geo CD. Les deux sont des cores openFPGA. Le BIOS, les jeux et les disques,
c'est à vous de les fournir.

Les noms des réglages apparaissent ici en anglais, tels que la Pocket les affiche.

## Sommaire

1. [Ce dont vous avez besoin](#ce-dont-vous-avez-besoin)
2. [Lancer un jeu](#lancer-un-jeu)
3. [Commandes](#commandes)
4. [Le menu du core cartouche](#le-menu-du-core-cartouche)
5. [Le menu du core CD](#le-menu-du-core-cd)
6. [Jeux sur cartouche](#jeux-sur-cartouche)
7. [Images de disque](#images-de-disque)
8. [Temps de chargement et vitesse](#temps-de-chargement-et-vitesse)
9. [Sauvegardes](#sauvegardes)
10. [Ce que fait un jeu et qui ressemble à des défauts](#ce-que-fait-un-jeu-et-qui-ressemble-à-des-défauts)
11. [En cas de problème](#en-cas-de-problème)

## Ce dont vous avez besoin

Téléchargez les deux fichiers zip depuis [Releases](https://github.com/uniplexed/neomillie/releases) et décompressez
chacun à la racine de la carte SD, en fusionnant les dossiers. Ajoutez ensuite vos propres fichiers. Si vous n'avez jamais préparé de core Neo Geo,
[Getting started](getting-started.md) va d'une carte vide à un jeu en cartouche, en anglais.

Pour les jeux sur cartouche, dans `Assets/ng/common/` :

| Fichier | Rôle |
|---|---|
| `uni-bios_4_0.rom` | L'UniBIOS 4.0 |
| `000-lo.lo` | La ROM LO |
| `sfix.sfix` | La couche de texte du BIOS |
| Un dossier par jeu | Les ROM du jeu selon l'organisation Darksoft : `srom`, `prom`, `crom0`, `m1rom`, `vroma0`, et `prom1` si le jeu en a une |

Le dossier d'un jeu porte le nom qu'attend son entrée dans la liste du core. Si vous utilisez déjà le core Neo Geo
Overdrive, votre BIOS et vos dossiers de jeux fonctionnent ici tels quels. [Jeux sur cartouche](#jeux-sur-cartouche)
explique comment trouver le nom de chaque dossier.

Pour les disques, dans `Assets/ngcd/common/` :

| Fichier | Rôle |
|---|---|
| `uni-bioscd.rom` | L'UniBIOS CD, de 524 288 octets exactement. Le core la charge par son nom |
| `000-lo.lo` | La ROM LO |
| Un dossier par disque | Le `.cue` du disque avec son `.bin` à côté, par exemple `Metal Slug/Metal Slug.cue` et `Metal Slug.bin` |

Un disque doit être un CUE avec un BIN. [Images de disque](#images-de-disque) explique comment convertir les autres
formats.

Les deux cores démarrent l'UniBIOS. Ils peuvent aussi utiliser un BIOS original : placez son fichier à côté de l'UniBIOS
et choisissez-le dans l'entrée BIOS de Core Settings. La Pocket garde ce choix pour la fois suivante, et Reset All to
Defaults revient à l'UniBIOS une fois que vous quittez le core avec Quit et le rouvrez (Reset Core garde le BIOS déjà
chargé). Le core utilise le BIOS tel quel : le BIOS doit correspondre à la console choisie dans le menu.

| Core | Réglage | BIOS |
|---|---|---|
| Cartouche | AES/MVS activé (MVS) | `sp-s2.sp1` |
| Cartouche | AES/MVS désactivé (AES) | `neo-epo.sp1` |
| CD | CD/CDZ désactivé | `top-sp1.bin` |
| CD | CD/CDZ activé | `neocd.bin` |

Avec un BIOS original, Region n'a aucun effet dans le core cartouche, et `neocd.bin` s'arrête à la vérification de
protection des disques protégés. Avec un BIOS original, on a seulement vérifié qu'un jeu démarre : vos retours sont les
bienvenus.

## Lancer un jeu

Core cartouche : sur la Pocket, ouvrez openFPGA, puis Neo Geo, et choisissez un jeu dans la liste. Le core charge le BIOS
et les ROM du jeu, puis démarre.

Core CD : ouvrez openFPGA, puis Neo Geo CD, puis NeoMillieCD. Le BIOS se charge et affiche son propre écran. Ouvrez le menu
de la Pocket, allez dans Core Settings et choisissez le `.cue` du disque sur l'entrée Disc. Le BIOS trouve le disque et le
lance. Pour changer de disque, choisissez un autre `.cue` de la même façon. Pour un jeu qui demande un autre disque,
utilisez Lid Open dans le menu.

> **Chargez le `.cue` d'un disque fait avec le NeoMillie Converter.** L'entrée Disc n'affiche que les fichiers `.cue`, et
> c'est le `.cue` qui fait jouer correctement la musique dans tous les jeux. Si votre disque n'est pas encore un `.cue`
> avec un seul `.bin`, convertissez-le d'abord avec le NeoMillie Converter.

Pour quitter l'un ou l'autre core, ouvrez le menu de la Pocket et choisissez Quit. La Pocket écrit alors vos sauvegardes
sur la carte SD, donc terminez chaque session avec Quit.

## Commandes

| Pocket | Neo Geo |
|---|---|
| Croix directionnelle | Joystick |
| A, B, X, Y | A, B, C, D |
| Start | Start |
| Select | Select sur la console de salon, et une pièce en mode arcade |
| L | A et B ensemble, A, B et C ensemble, ou turbo |
| R | C et D ensemble, A, B et C ensemble, ou turbo |

Le rôle de L et R se règle dans [L/R Buttons](#lr-buttons). Une seconde manette, branchée au Dock, est le joueur 2.

## Le menu du core cartouche

Avec un jeu en cours, ouvrez le menu de la Pocket et allez dans Core Settings. La Pocket liste les éléments du core dans
l'ordre ci-dessous, avec les mêmes numéros que l'image. Sur la Pocket, ils forment une seule liste ; les noms
de groupe sont ceux de ce manuel.

![Le menu du core cartouche, avec la valeur par défaut de chaque élément](img/menu-cart.svg)

La plupart des éléments agissent immédiatement. Quatre redémarrent le jeu quand vous les changez : Reset Core, AES/MVS,
Region et CPU Overclock. Sauvegardez votre partie avant d'y toucher.

La Pocket mémorise chaque élément pour la fois suivante, sauf MVS DIP, Memory Card Unplugged, Mute et ADPCM-A Channel, qui
reprennent leur valeur par défaut à chaque ouverture du core.

### Système

1. Reset Core. Redémarre la console. Avant cela, le core écrit la carte mémoire sur la carte SD, et en mode MVS la RAM de
   sauvegarde aussi : un redémarrage conserve donc la sauvegarde.

2. AES/MVS. Activé correspond à la borne d'arcade (MVS), et c'est la valeur par défaut ; désactivé correspond à la
   console de salon (AES). L'UniBIOS suit cet élément d'elle-même : l'élément SYSTEM du menu propre à l'UniBIOS n'a aucun
   effet ici. En mode MVS, Select insère une pièce et le jeu conserve ses réglages et ses meilleurs scores dans la RAM de
   sauvegarde. Le changer redémarre le jeu.

3. Region. Japan, USA ou Europe, ou From the BIOS, la valeur par défaut, pour laisser le choix au réglage propre de
   l'UniBIOS. Les jeux utilisent la région pour choisir leur langue, et certains pour afficher ou masquer le sang. Cela
   ne fonctionne qu'avec l'UniBIOS : un BIOS original a sa région intégrée, et ce réglage ne la change pas. Le
   changer redémarre le jeu.

4. MVS DIP. Les interrupteurs DIP de la borne d'arcade. Settings ouvre le menu de test et de réglages de la borne,
   Freeplay permet de jouer sans pièces, et Freeze arrête le jeu tant qu'il est activé. La liste propose aussi chaque
   paire ainsi que les trois ensemble. Si Settings ne fait rien, utilisez Reset Core avec Settings activé.

5. Memory Card Unplugged. La console ne voit plus aucune carte mémoire. Utile pour un jeu qui pose des questions sur la
   carte à chaque démarrage, si vous ne voulez pas qu'il le fasse.

6. CPU Overclock. La vitesse du processeur principal de la console : 12 MHz comme l'original, 16 MHz ou 24 MHz. Un
   processeur plus rapide en fait davantage à chaque image, si bien que les scènes qui ralentissent sur une vraie
   console ralentissent moins. Le rythme du jeu suit les 60 images par seconde de
   l'écran, et le son et la synchronisation de l'image restent tels quels. Le changer redémarre le jeu. Il remplace
   l'overclocking du processeur du core Neo Geo Overdrive : 24 MHz est la vitesse de processeur de son réglage, 16 MHz
   un palier intermédiaire, et ici la valeur par défaut est le 12 MHz d'origine. Overdrive laisse en plus le processeur
   écrire directement dans la mémoire vidéo. Ce core garde la puce vidéo de la console entre les deux et fait attendre
   le processeur accéléré. Certains jeux supportent mal un processeur plus rapide : Pulstar perd tout son son au-dessus
   de 12 MHz, jouez-y donc à 12 MHz.

### Vidéo

7. PAL Output. Fait tourner l'image de la console à 50 images par seconde, la cadence de la norme PAL, comme sur une
   console européenne. Désactivé, la valeur par défaut, donne 60. Avec lui activé, les jeux sont un peu plus lents.
   L'image garde ses 224 lignes.

8. 320/304 H Video Output. Activé affiche les 320 colonnes que dessine la console. Désactivé, la valeur par défaut,
   affiche les 304 colonnes centrales et masque ainsi les colonnes des bords, où beaucoup de jeux laissent des parasites.

9. Video Scaler output. La forme de l'image sur l'écran de la Pocket : 19:15, 160:144, 4:3 ou 16:9. La première est la
   valeur par défaut. Le choix 16:9 est prévu pour un téléviseur branché au Dock.

10. Screen X Position. Déplace l'image vers la gauche ou la droite, de -32 à 32 pixels. Un nombre positif la déplace vers
    la droite.

11. Screen Y Position. Déplace l'image vers le haut ou le bas, de -16 à 16 lignes. Un nombre positif la déplace vers le
    bas.

### Audio

12. Stereo Mix. Mélange les canaux gauche et droit : None, 25 %, 50 % ou 100 %, ce qui donne du mono. Certains jeux
    placent un son entièrement d'un seul côté, ce qui fatigue au casque ; un peu de mélange l'atténue.

13. Mute. Coupe une ou plusieurs des quatre sources de la puce sonore : la musique FM, les échantillons courts (A), les
    échantillons longs (B) et les canaux d'onde carrée (PSG). La liste propose toutes les combinaisons.

14. ADPCM-A Channel. Les échantillons courts passent sur six canaux. Cet élément en coupe un, ou n'en laisse jouer qu'un
    seul (Solo).

Mute et ADPCM-A Channel servent à écouter comment un jeu construit son son. Pour jouer, laissez-les sur None.

### Commandes

<a id="lr-buttons"></a>

15. L/R Buttons. Les boutons Neo Geo que déclenchent L et R.

| Réglage | L | R |
|---|---|---|
| A+B / C+D, par défaut | A et B | C et D |
| ABC / C+D | A, B et C | C et D |
| A+B / ABC | A et B | A, B et C |
| Turbo / C+D | turbo | C et D |
| A+B / Turbo | A et B | turbo |

Turbo / C+D et A+B / Turbo font d'une gâchette une touche turbo. Tant que vous la maintenez, chacun des boutons A, B, C
et D que vous maintenez aussi est appuyé et relâché en boucle, à la vitesse réglée par Turbo Rate. Dès que vous lâchez
la touche turbo, ils redeviennent des boutons normaux : maintenir A seul charge toujours un tir. Le turbo agit
uniquement sur les boutons que vous maintenez.

16. Turbo Rate. La vitesse du turbo : 10, 15 ou 30 appuis par seconde. 15 est la valeur par défaut. Un jeu qui ne lit pas
    les boutons à chaque image peut manquer des appuis à 30 ; choisissez alors une vitesse plus lente.

## Le menu du core CD

À la place d'AES/MVS, de MVS DIP et de Memory Card Unplugged, le core CD a quatre éléments à lui : trois en tête de liste,
et Lid Open après CPU Overclock. Les autres sont les mêmes que dans le core cartouche et font la même chose.

![Le menu du core CD, avec la valeur par défaut de chaque élément](img/menu-cd.svg)

Reset Core, CD/CDZ, Region, Fast Loading et CPU Overclock redémarrent le jeu. Après un redémarrage, le BIOS repart de zéro et le disque
reste en place. La Pocket mémorise tout sauf Lid Open, Mute et ADPCM-A Channel.

1. Reset Core. Redémarre la console, après avoir écrit la carte mémoire sur la carte SD.

2. CD/CDZ. Choisit la console que reproduit le core. Désactivé, la valeur par défaut, correspond à la première Neo Geo
   CD, qui lit le disque en vitesse simple. Activé correspond à la CDZ, qui lit en double vitesse et charge donc en à peu
   près moitié moins de temps. L'UniBIOS suit cet élément d'elle-même. Le changer redémarre le jeu.

3. Region. US, EU, JP ou AS (Asia). US est la valeur par défaut. C'est la région que déclare la console elle-même, et les
   jeux l'utilisent comme le réglage Region du core cartouche. La changer redémarre le jeu.

4. Fast Loading. Lit les données du disque à quatre fois la vitesse simple, que CD/CDZ soit activé ou non. La
   musique du disque est toujours jouée à vitesse normale. Il n'est testé qu'avec l'UniBIOS : si
   un jeu se comporte mal avec lui, commencez par le désactiver. Il est activé par défaut. Pour charger comme la
   console d'origine, désactivez-le : le disque est alors lu à vitesse simple avec CD/CDZ désactivé, comme sur la
   première Neo Geo CD, et à vitesse double avec CD/CDZ activé, comme sur la CDZ. Laissez CPU Overclock sur 12 MHz
   (original) pour la vitesse du processeur de la console. Le changer redémarre le jeu.

5. CPU Overclock. Comme dans le core cartouche. Sur un disque, il raccourcit aussi un peu les chargements, car le processeur
   fait lui-même une partie de chaque chargement. Certains jeux le supportent mal : Pulstar perd ses effets sonores
   au-dessus de 12 MHz, jouez-y donc à 12 MHz.

6. Lid Open. Le capot de la console, pour changer de disque pendant une partie. Activez-le, choisissez le `.cue` de
   l'autre disque dans l'entrée Disc de Core Settings, puis désactivez-le. La console voit le capot s'ouvrir et se
   fermer, comme une vraie Neo Geo CD, et le lecteur lit le nouveau disque ; la suite dépend du BIOS et du jeu. Il est
   désactivé à chaque ouverture du core.

Les éléments 7 à 16 sont PAL Output, 320/304 H Video Output, Video Scaler output, Screen X Position, Screen Y Position,
Stereo Mix, Mute, ADPCM-A Channel, L/R Buttons et Turbo Rate, tels que décrits plus haut. Sur un disque, deux choses diffèrent : Stereo
Mix mélange aussi la musique du disque, et Mute laisse la musique jouer. De plus, la source B de Mute n'a aucun effet, car
la Neo Geo CD n'a pas d'échantillons longs.

## Jeux sur cartouche

Le core lit chaque jeu comme un dossier de fichiers ROM déchiffrés selon l'organisation Darksoft, dans
`Assets/ng/common/`. Ce sont les dossiers qu'utilise le core Neo Geo Overdrive, et les dossiers Darksoft décompressés
qu'accepte le core Neo Geo de MiSTer. Les fichiers n'ont pas d'extension :

| Fichier | Contenu |
|---|---|
| `prom` | Le programme du 68000 |
| `prom1` | La suite du programme, seulement pour les jeux qui en ont une |
| `srom` | La couche de texte du jeu |
| `m1rom` | Le programme son du Z80 |
| `vroma0` | Les échantillons sonores |
| `crom0` | Les sprites |

### Le nom du dossier

Chaque jeu de la liste du core est un fichier JSON dans `Assets/ng/uniplexed.NeoMillie/`, qui porte le nom du jeu. Un
set clone (une autre édition, un bootleg ou un hack) est dans son dossier `_alternatives/`, que la Pocket affiche comme
un dossier.
Ouvrez-le dans un éditeur de texte : `data_path` est le nom du dossier qu'attend le jeu, et `data_slots` la liste des
fichiers qu'il charge. Ce nom est le nom court du set, en général celui de MAME :

| Jeu | Dossier |
|---|---|
| Metal Slug | `mslug` |
| Metal Slug X | `mslugx` |
| Metal Slug 3 | `mslug3` |
| The King of Fighters '98 | `kof98` |
| Garou - Mark of the Wolves | `garou` |

La carte SD ressemble alors à ceci :

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0
        mslug3/
            prom  prom1  srom  m1rom  vroma0  crom0

La liste affiche tous les jeux que le core prend en charge, que leur dossier soit sur la carte ou non. Au lancement d'un
jeu dont le dossier manque ou est incomplet, la Pocket s'arrête sur une erreur qui nomme le slot sans fichier : `PROG`
pour `prom`, `PROG1` pour `prom1`, `SROM` pour `srom`, `MROM` pour `m1rom`, `VROM` pour `vroma0` et `CROM` pour `crom0`.

### N'afficher que vos jeux

Pour ne voir que les jeux qui sont sur votre carte,
lancez `uniplexed-NeoMillie-games.py`, que le zip du core place à la racine de la carte. Il faut Python 3.8 ou plus
récent (sous Windows, la commande peut être `py` au lieu de `python`). Depuis la racine de la carte :

    python uniplexed-NeoMillie-games.py

Le script déplace le JSON de chaque jeu auquel il manque un fichier vers `uniplexed-NeoMillie-hidden/`, à la racine de
la carte, et indique combien de jeux restent dans la liste. Relancez-le après avoir ajouté des jeux : ceux dont les
fichiers sont désormais sur la carte reviennent. Une nouvelle version du core décompressée sur la carte rétablit la
liste complète, donc relancez-le aussi après une mise à jour. Il déplace aussi
vers `_alternatives/` la carte mémoire d'un set clone enregistrée avec la 0.6.1 ou avant, là où la Pocket la cherche
désormais. Pour afficher de nouveau tous les jeux :

    python uniplexed-NeoMillie-games.py --all

### Ce que le core lit, et ce qui demande d'abord un outil

| Vos jeux | Sur la carte tels quels | Avec un outil avant | Pourquoi |
|---|---|---|---|
| Dossiers Darksoft | Oui | Facultatif : le plugin de jeux ou le convertisseur crée des fichiers `.mlz`, qui prennent moins de place | |
| Fichiers `.zip` Darksoft | Non | Le convertisseur ou le plugin de jeux crée des fichiers `.mlz` ou `.neo` | Le core lit des fichiers ; le contenu d'un zip passe par le convertisseur |
| `.mlz` | Oui | Créé par le convertisseur ou le plugin de jeux | |
| `.neo` créé par le convertisseur | Oui, avec les réglages exacts de la liste de jeux | | |
| `.neo` d'autres outils | Oui, s'il est déchiffré : réglages de l'en-tête du fichier | Facultatif : le convertisseur ou le plugin de jeux ajoute les réglages de la liste de jeux | L'en-tête distingue la plupart des jeux, pas tous (voir plus bas) |
| Sets `.zip` MAME | Non | Le convertisseur, avec lithogen installé (voir plus bas) | Chaque set répartit un jeu dans ses propres fichiers de puces, et beaucoup sont chiffrés |
| Fichiers `.neo` chiffrés | Non | Aucun : partez du zip MAME avec lithogen | Le déchiffrement exige une région entière d'un coup, fait une fois sur un PC |
| Fichiers pour MiSTer ou une NeoSD | | Le convertisseur avec `--format neo`, à partir de l'un des précédents | `.mlz` est le format propre à NeoMillie |

### Sets MAME

NeoMillie Converter prend les zips MAME. Il les lit avec [lithogen](https://github.com/carmiker/lithogen), un outil
gratuit (licence BSD) qui déchiffre un set et l'écrit en un seul fichier `.neo`, puis il transforme ce fichier en `.mlz`,
en `.neo` ou en dossier Darksoft, comme pour n'importe quel autre jeu. Vous installez lithogen vous-même, comme vous
installez chdman pour les disques CHD. La zone *Tools* de l'onglet Cartridges indique où le convertisseur l'a trouvé, ou
signale qu'il manque et où l'obtenir, et *Locate…* vous laisse le choisir. Le script accepte `--lithogen PATH` pour la
même chose :

    python cart_convert.py "chemin/vers/le/romset MAME" DEST --lithogen chemin/vers/lithogen

Un clone qui a besoin de son zip parent, comme Puzzle De Pon! R!, le trouve parmi les zips placés à côté de lui.

Le plugin de jeux ne peut pas convertir les zips MAME. pupdate et Pocket Sync exécutent un plugin dans un bac à sable qui
ne peut pas lancer un autre programme, et lithogen en est un. Utilisez NeoMillie Converter pour ces zips.

Vous pouvez aussi lancer lithogen vous-même, puis copier ses fichiers `.neo` vers `Assets/ng/uniplexed.NeoMillie/` ou
les compresser avec le plugin de jeux ou le convertisseur :

    lithogen -o out/ "chemin/vers/le/romset MAME"

La version 0.1.0 de lithogen a été testée sur 170 zips MAME :

- 157 sont devenus des fichiers `.neo`, identiques à ceux d'autres outils pour les mêmes jeux. Huit d'entre eux, chiffrés
  compris (The King of Fighters '97 et '99, Garou, Metal Slug et Metal Slug 5, SNK vs. Capcom, NAM-1975, Puzzle De Pon! R!),
  ont été testés sur la Pocket.
- 12 ont été ignorés car lithogen ne connaît pas ces sets, pour la plupart des homebrews.
- Puzzle De Pon! R! a besoin de son zip parent, indiqué avec `-p` :
  `lithogen -p puzzledp.zip -o out/ puzzldpr.zip`.
- Super Bubble Pop sort avec un mauvais programme et ne démarre pas.

Signalez les défauts de lithogen à son auteur.

### Un fichier par jeu : `.mlz` et `.neo`

Un jeu peut tenir dans un seul fichier au lieu d'un dossier de fichiers de puces. Il en existe deux sortes :

- `.neo` : le jeu entier dans un fichier non compressé, avec la structure qu'utilise MiSTer.
- `.mlz` : le même jeu compressé avec [MillieLZ](https://github.com/uniplexed/millielz). Il est plus petit, et le core le
  décompresse pendant le chargement.

Chacun fonctionne avec le seul fichier. Les jeux dans des dossiers Darksoft continuent de fonctionner tels quels. La
Pocket charge le fichier avec sa barre de chargement, puis le core dessine la sienne pendant qu'il décompresse le jeu.

Vous pouvez choisir un autre jeu dans le menu du core.

L'onglet Cartridges du NeoMillie Converter les crée. Il accepte les dossiers Darksoft, les sets Darksoft en `.zip`, les
zips MAME (avec lithogen installé), et les fichiers `.neo` et `.mlz`. *Add folder…* trouve aussi les jeux situés plus
bas dans le dossier : un dossier avec `prom` et `crom0` compte comme un jeu, et la recherche s'arrête là. L'onglet a les
mêmes boutons et options que l'onglet Discs, et un choix de plus, le format :

- *Compressed (.mlz)*, par défaut ;
- *One file (.neo)* ;
- *Darksoft folder*, pour reconvertir un `.neo` ou un `.mlz` en fichiers de puces.

Avec *SD card layout* activé, choisissez la racine de la carte SD. Un `.mlz` ou un `.neo` va dans
`Assets/ng/uniplexed.NeoMillie/`, et un dossier Darksoft dans `Assets/ng/common/<set>/`.

Le nom d'un fichier est le titre de la liste des jeux quand le jeu y figure, par exemple
`Metal Slug - Super Vehicle-001`, et le nom du dossier ou du fichier sinon. Les caractères que FAT et exFAT refusent
deviennent des espaces. Si deux noms sont alors identiques, le nom du set est ajouté entre crochets. Double-cliquez sur un
nom pour le changer.

Certains jeux, comme Metal Slug 5, ont besoin de réglages particuliers pour tourner. Le convertisseur les met dans le
fichier. Il reconnaît un jeu à son nom dans la liste et, si le fichier s'appelle autrement, au numéro de catalogue
contenu dans la ROM. Quand une ligne indique *done, not in the game list*, le jeu a été converti mais n'a reçu aucun
réglage : il ne tourne donc que s'il n'en a pas besoin.

Chaque fichier est écrit sous un nom temporaire, relu et comparé à la source, et renommé seulement ensuite. Après une
erreur ou *Cancel*, la destination ne contient que des fichiers complets. Un jeu déjà présent dans la destination est
ignoré, sauf si *Overwrite* est activé. Vos fichiers sont seulement lus. Le convertisseur garde un jeu à la fois en
mémoire, jusqu'à environ 100 Mo, et compresse ses parties en parallèle.

Le script fait la même chose :

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]

Les sets MAME et les `.neo` chiffrés ne sont pas lus (voir [Sets MAME](#sets-mame)). Pour un dossier Darksoft, le format
est `darksoft` et DEST est le dossier qui contient les jeux, `Assets/ng/common` sur la carte.

### Fichiers `.neo` d'autres outils

Un `.neo` créé par un autre outil fonctionne tel quel. Copiez-le dans `Assets/ng/uniplexed.NeoMillie/` et choisissez-le.
Il doit remplir deux conditions :

- Ses données sont déchiffrées, sous la forme qu'utilisent MiSTer et NeoSD. Un fichier qui contient encore des données
  chiffrées ne démarre pas.
- Il tient dans les tailles du core : 9 Mo de programme, 512 Ko chacun pour la ROM fix et la ROM Z80, 16 Mo de son
  (ADPCM-A et B ensemble) et 64 Mo de graphismes.

Huit fichiers faits avec lithogen (listés sous [Sets MAME](#sets-mame)) et trois issus d'un set Geolith (The King of
Fighters 2000 et Metal Slug 3 sans SMA, et Ghost Pilots) ont été testés sur la Pocket.

Le core prend les réglages de protection de chaque jeu dans l'en-tête du fichier (le numéro de catalogue, les tailles et
le nom), comme le fait MiSTer. Il gère aussi certains fichiers que la table de MiSTer ne connaît pas : Metal Slug 3 et
The King of Fighters 2000 dans leurs versions sans la puce SMA, The King of Fighters '99 coréen et le set SVC Chaos PCB de
9 Mo. Quand l'en-tête n'a pas de numéro de catalogue, le core le lit dans le programme.

Deux limites :

- Un hack, un bootleg ou un prototype dont la protection n'est pas identifiée par l'en-tête peut ne pas démarrer.
- Fatal Fury 3, Real Bout Fatal Fury 2, The King of Fighters '96 AES, '97, '98 AES et 2001 AES, et Ninja Combat ont, sur la
  vraie cartouche, une attente graphique que l'en-tête n'indique pas. Ces fichiers tournent donc sans elle, comme sur
  MiSTer. The King of Fighters '97 a tourné normalement ainsi sur une Pocket.

Le convertisseur peut ajouter à un tel fichier les réglages exacts de la liste de jeux. Donnez-lui le nom du set :

    python cart_convert.py "game.neo" DEST --format neo --set kof97

Le plugin de jeux fait de même lorsqu'il compresse un `.neo` portant le nom du set, comme `kof97.neo`. lithogen écrit
ces noms.

### Utiliser vos fichiers ailleurs

Un `.neo` créé par le convertisseur ou par `cart_convert.py` a la même structure que les autres fichiers `.neo`. NeoMillie
garde ses réglages dans une partie de l'en-tête que MiSTer ne lit pas. Ces fichiers n'ont pas été testés sur un MiSTer
ou une NeoSD.

Un `.mlz` n'est lu que par NeoMillie, et le plugin de jeux crée des fichiers `.mlz`. Pour faire des fichiers destinés à un
autre appareil, utilisez le convertisseur ou le script avec `--format neo`. Tous deux savent aussi reconvertir un `.mlz`
en `.neo` :

    python cart_convert.py "game.mlz" DEST --format neo

## Images de disque

Le core lit un disque sous la forme d'un `.cue` qui nomme un `.bin` ou un `.mlcd`, avec des pistes de type `MODE1/2352`
et `AUDIO`.

Tout autre format doit d'abord passer par l'onglet Discs du NeoMillie Converter, joint à chaque
[release](https://github.com/uniplexed/neomillie/releases). L'onglet Cartridges, pour les jeux, est décrit dans
[Un fichier par jeu](#un-fichier-par-jeu--mlz-et-neo). Le convertisseur lit :

- un `.cue` avec des fichiers BIN, ISO ou WAV, un par piste ou partagés, de l'audio big-endian (`MOTOROLA`), ou de
  l'audio MP3, OGG, FLAC, APE ou Opus ;
- CloneCD (`.ccd` avec son `.img`), Alcohol 120% (`.mds` avec son `.mdf`, version 1), Nero (`.nrg`) et DiscJuggler
  (`.cdi`, versions 2, 3 et 3.5) ;
- CHD (`.chd`).

Le convertisseur ne modifie pas vos fichiers et écrit un dossier par disque, contenant un CUE et un BIN. Il écrit chaque
disque sous un nom temporaire et ne le renomme qu'une fois complet : seuls des disques complets apparaissent donc dans
la destination. Il ignore un disque déjà présent dans la destination, sauf si vous demandez de l'écraser. Il refuse les
pistes `MODE2` et les disques à plusieurs sessions, que les jeux Neo Geo CD n'utilisent pas.

Avec *Compressed* dans la fenêtre, ou `--mlcd` pour le script, un disque devient un seul `.mlcd` à la place du BIN. Les
trois disques mesurés sont passés à une taille comprise entre la moitié et les deux tiers. Tout ce
que le jeu lit est conservé, musique comprise. Fast Loading
fonctionne comme avec un BIN. Le convertisseur écrit d'abord le BIN, le compresse, compare le `.mlcd` avec lui secteur par
secteur puis le supprime : la destination doit avoir de la place pour les deux pendant la conversion d'un disque. Seul le
core NeoMillieCD lit les `.mlcd` : gardez le BIN pour les autres cores et les émulateurs.

La compression est [MillieLZ](https://github.com/uniplexed/millielz), que nous avons créé pour les cores FPGA sur la Pocket.
D'autres cores peuvent aussi l'utiliser.

### La fenêtre

Téléchargez le fichier zip pour votre système et décompressez-le :

| Système | Fichier |
|---|---|
| Windows x64 | `NeoMillie-Converter-windows-x64.zip` |
| macOS sur Apple Silicon | `NeoMillie-Converter-macos-arm64.zip` |
| Linux x64 | `NeoMillie-Converter-linux-x64.zip` |

Chaque programme est construit avec PyInstaller et embarque son propre interpréteur Python, la boîte à outils Tcl/Tk qui
dessine la fenêtre et les bibliothèques dont Python se sert, comme zlib. Celui pour Linux embarque
en plus les bibliothèques X11, fontconfig et FreeType dont la fenêtre a besoin. Il s'utilise tel que téléchargé, c'est
pourquoi chaque zip pèse entre 7 et 9 Mo, contre 56 Ko pour les scripts. ffmpeg et chdman sont à télécharger à part :
voir [ffmpeg et chdman](#ffmpeg-et-chdman). Les licences de tout ce qu'ils contiennent sont dans
`THIRD-PARTY-LICENSES.txt`, dans chaque zip.

Les programmes sont non signés. La première fois, Windows SmartScreen pose la question : choisissez *More info*, puis
*Run anyway*. Sur macOS, ouvrez l'app une fois, fermez le message indiquant qu'elle ne peut pas être vérifiée, puis dans
Réglages Système, Confidentialité et sécurité, choisissez *Open Anyway*. Les Mac Intel utilisent
le script ci-dessous avec Python.

#### Pas à pas

1. Ouvrez le programme et choisissez l'onglet *Discs*. La fenêtre est vide au départ. L'onglet *Cartridges* a les mêmes
   boutons et options pour les jeux.

   ![La fenêtre du convertisseur, vide](img/converter-step1-empty.png)

2. Ajoutez vos disques. *Add discs…* choisit des fichiers image (`.cue`, `.chd`, `.ccd`, `.mds`, `.nrg`, `.cdi`) ;
   *Add folder…* choisit un dossier et trouve tous les disques qu'il contient, sous-dossiers compris. Chaque disque a
   une ligne avec son nom, son format et son état. Le nom est celui que porteront le dossier et les fichiers du disque
   sur la carte SD : double-cliquez dessus pour le changer. *Remove* retire de la liste les lignes sélectionnées.
3. Choisissez où vont les disques avec *Browse…*. Avec *SD card layout* activé, choisissez la racine de la carte SD, et
   chaque disque va dans `Assets/ngcd/common/`, où le core le cherche. Sans cette option, les disques vont dans le
   dossier que vous choisissez. Le convertisseur ignore un disque déjà présent, sauf si *Overwrite* est activé.
   *Compressed (.mlcd, NeoMillieCD core only)* écrit un `.mlcd` à la place du BIN, comme décrit plus haut.

   ![Quatre disques ajoutés, la carte SD comme destination, un CHD qui a besoin de chdman](img/converter-step2-added.png)

4. Regardez la colonne d'état. Un disque marqué *needs chdman* ou *needs ffmpeg* attend ce programme. Installez-le
   (voir [ffmpeg et chdman](#ffmpeg-et-chdman)), ou appuyez sur *Locate…* à côté du nom du programme, sous *Tools*, et
   choisissez le programme. Le disque passe alors à *pending*.

   ![chdman trouvé : tous les disques sont en attente](img/converter-step3-tools.png)

5. Appuyez sur *Convert*. La barre *Disc* suit le disque en cours de conversion, et *Total* toute la liste. *Cancel*
   arrête la conversion : le disque en cours est abandonné en entier, et les disques déjà
   terminés restent.

   ![Deux disques terminés, le troisième en cours de conversion](img/converter-step4-converting.png)

6. Quand toutes les lignes indiquent *done*, les disques sont prêts : un dossier par disque, chacun avec un `.cue` et un
   `.bin` ou un `.mlcd`. Mettez la carte SD dans la Pocket et, dans Core Settings du core CD, choisissez le `.cue` du disque sur
   l'entrée Disc. Un disque en échec indique pourquoi dans sa ligne ; les autres sont convertis quand même.

   ![Tous les disques terminés](img/converter-step5-done.png)

La fenêtre mémorise la destination, l'état de *SD card layout* et de *Compressed* et l'emplacement de ffmpeg et de `chdman`.

### Le script

`NeoMillie-Converter-python.zip` contient le même convertisseur sous forme de scripts Python, pour tout système avec
Python 3.8 ou plus récent :

    python cd_convert.py SOURCE... DEST [--name NAME] [--overwrite] [--mlcd]
    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]
    python converter_gui.py

SOURCE est une image de disque ou un dossier. Pour l'organisation du core, DEST est `<SD card>/Assets/ngcd/common`. Le nom
de chaque disque est celui de l'image jusqu'à sa première parenthèse ou son premier crochet, donc
`Metal Slug (1996)(SNK)(Jp-US)[!]` devient `Metal Slug`. `--name` le fixe pour un disque. Sous Linux, la fenêtre peut
avoir besoin du paquet `python3-tk` de la distribution.

### ffmpeg et chdman

Les deux sont des téléchargements séparés. Le convertisseur les cherche à côté de lui, puis dans le PATH, et dans la
fenêtre vous pouvez les indiquer avec *Locate…*.

| Nécessaire pour | Windows | macOS | Debian et Ubuntu |
|---|---|---|---|
| Audio compressé : ffmpeg | `winget install Gyan.FFmpeg` | `brew install ffmpeg` | `sudo apt install ffmpeg` |
| CHD : chdman | `chdman.exe` de [MAME](https://www.mamedev.org/) | `brew install rom-tools` | `sudo apt install mame-tools` |

## Temps de chargement et vitesse

Trois réglages changent la durée de chargement d'un disque. Les temps du tableau additionnent sept chargements de The King
of Fighters '99, chronométrés par le core lui-même sur une Pocket.

| CD/CDZ | Fast Loading | CPU Overclock | Sept chargements |
|---|---|---|---|
| Désactivé | Désactivé | 12 MHz | 66,3 s |
| Activé | Désactivé | 12 MHz | 38,4 s |
| Désactivé | Activé | 12 MHz | 27,8 s |
| Activé | Activé | 12 MHz | 27,8 s |
| Activé | Activé | 16 MHz | 24,5 s |
| Activé | Activé | 24 MHz | 23,6 s |

Fast Loading est activé par défaut. Il fait gagner le plus de temps. Pour des chargements comme sur
la console d'origine, désactivez-le et choisissez la console avec CD/CDZ. Le CPU Overclock ne raccourcit guère les
chargements ; il sert surtout contre les ralentissements des scènes très animées, et 12 MHz est la valeur d'origine.

## Sauvegardes

| Core | Sauvegarde | Fichier sur la carte SD |
|---|---|---|
| Cartouche | Carte mémoire, une par jeu | `Saves/ng/uniplexed.NeoMillie/`, au nom du jeu, `.sav` ; celle d'un set clone dans son `_alternatives/` |
| Cartouche, mode MVS | RAM de sauvegarde : les réglages de la borne, les meilleurs scores et la comptabilité | `Saves/ng/common/backup.bak` |
| CD | Carte mémoire, une pour tous les disques | `Saves/ngcd/common/uni-bioscd.sav` |

La Pocket écrit ces fichiers quand vous choisissez Quit, quand elle passe en veille et quand vous l'éteignez depuis son
menu. Le core les écrit aussi lors de Reset Core. Jusque-là, ce que vous sauvegardez dans un jeu reste dans la mémoire de
la console.

Les sauvegardes du core Neo Geo Overdrive ne se chargent pas dans celui-ci, et il n'existe pas de convertisseur.

### Save states

Les deux cores gèrent les save states propres à la Pocket. Choisissez Save State dans le menu de la Pocket pour garder
le jeu exactement là où il en est, et Load State pour y revenir. L'état porte le nom du jeu ; sur le core CD, celui du
disque choisi dans l'entrée Disc.

Pendant qu'un état est enregistré ou chargé, le jeu s'arrête. L'état du core CD fait de 3 à 3,6 Mo dans les jeux
testés, et l'enregistrer ou le charger prend un moment ; la musique du disque se tait puis revient. L'état du
core cartouche est bien plus petit. Les états créés avec la 0.6.2 se chargent dans la 0.6.3. Ceux créés avec la 0.6.1 ne se chargent pas dans la 0.6.2 ni après.

Un état contient le contenu de la console et laisse les fichiers de la carte SD tels quels : chargez-le avec le même jeu
et, sur le core CD, le même disque. La sauvegarde propre du jeu est écrite comme décrit plus haut.

## Ce que fait un jeu et qui ressemble à des défauts

Fatal Fury 3 sur CD noircit l'écran pendant presque une seconde juste après le premier « Fight » d'un match, et de nouveau
plus brièvement à la fin d'une manche. C'est le jeu lui-même qui le fait : il coupe l'image pendant qu'il remplace les
voix du présentateur par celles des combattants, soit un quart de mégaoctet copié par le processeur. Une vraie console y
passe le même temps. Avec le CPU Overclock à 24 MHz, la copie, et donc l'écran noir, sont plus courts.

L'élément SYSTEM de l'UniBIOS affiche un type de console et permet de le changer ; dans ces cores, le type de
console vient d'AES/MVS pour les cartouches et de CD/CDZ pour les disques.

Le jeu redémarre quand vous changez AES/MVS, Region, CD/CDZ, Fast Loading ou le CPU Overclock. C'est ainsi que le nouveau réglage
s'applique.

## En cas de problème

| Ce que vous voyez | Ce qu'il faut vérifier |
|---|---|
| Le BIOS CD indique qu'il n'y a pas de disque | Le `.cue` nomme exactement un `.bin`, dans le même dossier et avec la même orthographe. Ses pistes sont `MODE1/2352` ou `AUDIO`. Un CUE avec des fichiers `WAVE`, plusieurs lignes `FILE` ou `MODE1/2048` demande le [convertisseur](#images-de-disque) |
| Un disque ne charge plus ou se comporte mal avec Fast Loading activé | Désactivez Fast Loading et réessayez |
| Un jeu sur cartouche s'arrête sur une erreur de slot sans fichier | Son dossier dans `Assets/ng/common/` porte le nom qu'attend la liste, et contient tous les fichiers cités dans [Jeux sur cartouche](#jeux-sur-cartouche) |
| Un jeu sur cartouche s'arrête en cours de chargement après un changement depuis le menu | Choisissez Quit et rouvrez le jeu |
| Une sauvegarde a disparu | Vous avez quitté le core sans passer par Quit. Voir [Sauvegardes](#sauvegardes) |
| Region n'a aucun effet sur une cartouche | Il faut l'UniBIOS |
| L'image est coupée à gauche ou à droite | Activez 320/304 H Video Output, ou déplacez-la avec Screen X Position |

Pour tout autre cas, ouvrez un ticket sur [github.com/uniplexed/neomillie](https://github.com/uniplexed/neomillie/issues)
en indiquant le core, la version, le BIOS, le jeu et les réglages.

[architecture.md](architecture.md), en anglais, décrit comment les cores sont construits.
