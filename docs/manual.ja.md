# NeoMillie ユーザーマニュアル

[English](manual.md) | [Español](manual.es.md) | [Français](manual.fr.md) | [Deutsch](manual.de.md) | [Italiano](manual.it.md) | [日本語](manual.ja.md)

Analogue Pocket 用の NeoMillie と NeoMillieCD 0.6.3 のマニュアルです。

NeoMillie は、Analogue Pocket でネオジオのゲームを遊ぶためのコアです。MiSTer プロジェクトのネオジオの RTL を移植しています。カートリッジのゲームは NeoMillie で家庭用 (AES) または業務用基板 (MVS) として動かし、ネオジオCDのディスクは NeoMillieCD で動かします。どちらも openFPGA のコアです。BIOS、ゲーム、ディスクはご自身で用意してください。

設定項目の名前は、Pocket の画面に表示されるとおり、英語のまま記載しています。

## 目次

1. [必要なもの](#必要なもの)
2. [ゲームの起動](#ゲームの起動)
3. [操作](#操作)
4. [カートリッジ版コアのメニュー](#カートリッジ版コアのメニュー)
5. [CD版コアのメニュー](#cd版コアのメニュー)
6. [カートリッジのゲーム](#カートリッジのゲーム)
7. [ディスクイメージ](#ディスクイメージ)
8. [読み込み時間と速度](#読み込み時間と速度)
9. [セーブデータ](#セーブデータ)
10. [故障に見えるゲームの動作](#故障に見えるゲームの動作)
11. [困ったとき](#困ったとき)

## 必要なもの

[Releases](https://github.com/uniplexed/neomillie/releases) から2つの zip をダウンロードし、それぞれを SD カードのルートに展開して、フォルダーを統合してください。そのあと、ご自身のファイルを追加します。Neo Geo のコアを初めて準備する場合は、[Getting started](getting-started.md)（英語）が空のカードからカートリッジのゲームまでを案内します。

カートリッジのゲームには、`Assets/ng/common/` に次のファイルを置きます。

| ファイル | 内容 |
|---|---|
| `uni-bios_4_0.rom` | UniBIOS 4.0 |
| `000-lo.lo` | LO ROM |
| `sfix.sfix` | BIOS のテキストレイヤー |
| ゲームごとに1つのフォルダー | Darksoft 形式のゲームの ROM。`srom`、`prom`、`crom0`、`m1rom`、`vroma0`、そしてゲームに `prom1` がある場合は `prom1` |

ゲームのフォルダー名は、コアのゲーム一覧の項目が想定している名前に合わせてください。Neo Geo Overdrive コアをすでにお使いの場合は、BIOS とゲームのフォルダーをそのまま使えます。各フォルダーの名前の調べ方は[カートリッジのゲーム](#カートリッジのゲーム)にあります。

ディスクには、`Assets/ngcd/common/` に次のファイルを置きます。

| ファイル | 内容 |
|---|---|
| `uni-bioscd.rom` | UniBIOS CD。ちょうど 524,288 バイトです。コアはこの名前で読み込みます |
| `000-lo.lo` | LO ROM |
| ディスクごとに1つのフォルダー | ディスクの `.cue` と、その隣に置いた `.bin`。例: `Metal Slug/Metal Slug.cue` と `Metal Slug.bin` |

ディスクは、1つの CUE と1つの BIN にする必要があります。ほかの形式の変換方法は[ディスクイメージ](#ディスクイメージ)を参照してください。

どちらのコアも UniBIOS で起動します。オリジナルの BIOS も使えます。そのファイルを UniBIOS と同じ場所に置き、Core Settings の BIOS 項目で選んでください。Pocket はこの選択を次回も記憶し、Reset All to Defaults を使うと、Quit でコアを終了して開き直したときに UniBIOS に戻ります (Reset Core では読み込み済みの BIOS のままです)。コアは BIOS をそのまま使うので、BIOS はメニューで選んだ本体に合わせる必要があります。

| コア | 設定 | BIOS |
|---|---|---|
| カートリッジ | AES/MVS オン (MVS) | `sp-s2.sp1` |
| カートリッジ | AES/MVS オフ (AES) | `neo-epo.sp1` |
| CD | CD/CDZ オフ | `top-sp1.bin` |
| CD | CD/CDZ オン | `neocd.bin` |

オリジナルの BIOS では、カートリッジ版コアの Region は効きません。また `neocd.bin` は、プロテクトのあるディスクではプロテクトチェックで止まります。オリジナルの BIOS では、ゲームが起動することだけを確認しているので、報告を歓迎します。

## ゲームの起動

カートリッジ版コア: Pocket で openFPGA を開き、Neo Geo を選び、一覧からゲームを選びます。コアが BIOS とゲームの ROM を読み込み、ゲームが始まります。

CD版コア: openFPGA を開き、Neo Geo CD、NeoMillieCD の順に選びます。BIOS が読み込まれ、BIOS の画面が表示されます。Pocket のメニューを開いて Core Settings に入り、Disc の項目でディスクの `.cue` を選ぶと、BIOS がディスクを見つけて起動します。ディスクを交換するときは、同じ方法で別の `.cue` を選びます。ゲームが別のディスクを求めたときは、メニューの Lid Open を使ってください。

> **NeoMillie Converter で作ったディスクの `.cue` を読み込んでください。** Disc の項目に表示されるのは `.cue` ファイルだけで、すべてのゲームで音楽が正しく鳴るのは `.cue` を読み込んだときです。ディスクがまだ「`.cue` と `.bin` 1つ」の形式でない場合は、先に NeoMillie Converter で変換してください。

どちらのコアも、終了するときは Pocket のメニューを開いて Quit を選びます。このとき Pocket がセーブデータを SD カードに書き込むので、遊び終えたら必ず Quit で終了してください。

## 操作

| Pocket | ネオジオ |
|---|---|
| 十字キー | レバー |
| A、B、X、Y | A、B、C、D |
| Start | Start |
| Select | 家庭用ではセレクト、業務用ではコイン |
| L | AとBの同時押し、AとBとCの同時押し、またはターボ |
| R | CとDの同時押し、AとBとCの同時押し、またはターボ |

L と R の動作は [L/R Buttons](#lr-buttons) で設定します。Dock 経由でつないだ2つ目のコントローラーは 2P になります。

## カートリッジ版コアのメニュー

ゲームの実行中に Pocket のメニューを開き、Core Settings に入ります。コアの項目は次の順に並んでおり、この節の番号もこの順番に対応しています。Pocket では1つの一覧として表示され、グループ名はこのマニュアルのものです。

![カートリッジ版コアのメニュー。各項目の初期値つき](img/menu-cart.svg)

ほとんどの項目は、変更するとすぐに反映されます。ただし Reset Core、AES/MVS、Region、CPU Overclock の4つは、変更するとゲームが再起動するので、先にセーブしてください。

Pocket は、すべての項目の設定を次回のために記憶します。ただし MVS DIP、Memory Card Unplugged、Mute、ADPCM-A Channel は、コアを開くたびに初期値に戻ります。

### システム

1. Reset Core。本体を再起動します。再起動の前に、コアがメモリーカードを SD カードに書き込みます。MVS モードではバックアップRAMも書き込むので、リセットしてもセーブデータは保たれます。

2. AES/MVS。オンは業務用基板 (MVS)、オフは家庭用 (AES) です。初期値はオンです。UniBIOS はこの項目の設定に自動で合わせるので、UniBIOS のメニューにある SYSTEM の項目はここでは効きません。MVS モードでは Select でコインが入り、ゲームは設定とハイスコアをバックアップRAMに保存します。変更するとゲームが再起動します。

3. Region。Japan、USA、Europe のいずれか、または From the BIOS です。From the BIOS を選ぶと、UniBIOS 自身の設定に任せます。初期値は From the BIOS です。ゲームはリージョンによって言語を選び、一部のゲームは流血表現の表示と非表示も切り替えます。UniBIOS 使用時のみ有効です。オリジナルの BIOS はリージョンが内蔵されていて、この項目では変わりません。変更するとゲームが再起動します。

4. MVS DIP。業務用基板の DIP スイッチです。Settings は基板のテストと設定のメニューを開き、Freeplay はコインなしで遊べるようにし、Freeze はオンの間ゲームを止めます。一覧には、2つずつの組み合わせと3つすべての組み合わせもあります。Settings で何も起きないときは、Settings をオンにしたまま Reset Core を使ってください。

5. Memory Card Unplugged。本体からメモリーカードが見えない状態にします。起動のたびにメモリーカードのことを尋ねてくるゲームで、それが煩わしいときに使います。

6. CPU Overclock。本体のメインプロセッサーの速度です。オリジナルと同じ 12 MHz、16 MHz、24 MHz から選びます。プロセッサーが速いと1フレームでこなせる処理が増えるので、実機で処理落ちする場面でも処理落ちが減ります。ゲームの進行は画面の毎秒60フレームに合わせており、音と映像のタイミングもそのままです。変更するとゲームが再起動します。Neo Geo Overdrive コアの CPU オーバークロックに代わる項目です。24 MHz はそのスイッチと同じプロセッサ速度、16 MHz はその中間で、このコアの初期設定は実機の 12 MHz です。Overdrive はプロセッサがビデオメモリに直接書き込めるようにもしていますが、このコアは本体のビデオチップを介したままにし、高速化したプロセッサを待たせます。ただし、速いプロセッサに合わないゲームもあります。Pulstar は 12 MHz より速くすると音がすべて鳴らなくなるので、12 MHz で遊んでください。

### ビデオ

7. PAL Output。本体の映像を、ヨーロッパの本体と同じく PAL 規格の毎秒50フレームで動かします。オフ (初期値) では60フレームです。オンにすると、ゲームの進みが少し遅くなります。映像の 224 ラインは変わりません。

8. 320/304 H Video Output。オンにすると、本体が描く320列すべてを表示します。オフ (初期値) では中央の304列を表示します。多くのゲームは両端の列に表示の乱れを残しており、オフではそれが隠れます。

9. Video Scaler output。Pocket の画面での映像の形です。19:15、160:144、4:3、16:9 から選びます。初期値は 19:15 です。16:9 は、Dock 経由でテレビにつなぐときのための選択肢です。

10. Screen X Position。映像を左右に動かします。範囲は -32 から 32 ピクセルで、正の数で右に動きます。

11. Screen Y Position。映像を上下に動かします。範囲は -16 から 16 ラインで、正の数で下に動きます。

### オーディオ

12. Stereo Mix。左右のチャンネルを混ぜます。None、25%、50%、100% から選び、100% はモノラルです。ゲームによっては音を片側だけから鳴らすものがあり、ヘッドホンでは耳が疲れます。少し混ぜると聴きやすくなります。

13. Mute。サウンドチップの4つの音源のうち、1つ以上を消音します。4つの音源は、FM 音源の音楽、短いサンプル音声 (A)、長いサンプル音声 (B)、矩形波チャンネル (PSG) です。一覧にはすべての組み合わせがあります。

14. ADPCM-A Channel。短いサンプル音声は6つのチャンネルで鳴ります。この項目では、そのうちの1つを消音するか、1つだけを鳴らします (Solo)。

Mute と ADPCM-A Channel は、ゲームが音をどう組み立てているかを聴くための項目です。遊ぶときは、どちらも None のままにしてください。

### 操作の設定

<a id="lr-buttons"></a>

15. L/R Buttons。ショルダーボタンを押したときに、どのボタンが押されるかを決めます。

| 設定 | L | R |
|---|---|---|
| A+B / C+D (初期値) | AとB | CとD |
| ABC / C+D | A、B、C | CとD |
| A+B / ABC | AとB | A、B、C |
| Turbo / C+D | ターボ | CとD |
| A+B / Turbo | AとB | ターボ |

Turbo / C+D と A+B / Turbo では、ショルダーボタンの片方がターボキーになります。ターボキーを押している間は、同時に押している A、B、C、D がそれぞれ Turbo Rate の速さで押す・離すを繰り返します。ターボキーを離すと通常のボタンに戻るので、A だけを押し続ければ溜め撃ちもできます。ターボは、同時に押しているボタンにだけ働きます。

16. Turbo Rate。ターボの速さです。1秒に10回、15回、30回から選びます。初期値は15回です。毎フレームボタンを読まないゲームでは、30回だと入力を取りこぼすことがあります。その場合は遅い速さを選んでください。

## CD版コアのメニュー

AES/MVS、MVS DIP、Memory Card Unplugged の代わりに、CD版コアには独自の項目が4つあり、3つは先頭に、Lid Open は CPU Overclock のあとにあります。残りはカートリッジ版コアと同じ項目で、動作も同じです。

![CD版コアのメニュー。各項目の初期値つき](img/menu-cd.svg)

Reset Core、CD/CDZ、Region、Fast Loading、CPU Overclock を変更すると、ゲームが再起動します。再起動後は BIOS がもう一度起動し、ディスクは入ったままです。Pocket は、Lid Open、Mute、ADPCM-A Channel 以外のすべてを記憶します。

1. Reset Core。メモリーカードを SD カードに書き込んでから、本体を再起動します。

2. CD/CDZ。コアがどちらの本体になるかを決めます。オフ (初期値) は初代のネオジオCDで、ディスクを等倍速で読みます。オンは CDZ で、2倍速で読むため、読み込みにかかる時間がおよそ半分になります。UniBIOS はこの項目の設定に自動で合わせます。変更するとゲームが再起動します。

3. Region。US、EU、JP、AS (アジア) から選びます。初期値は US です。本体が報告するリージョンで、ゲームはカートリッジ版コアの Region と同じように扱います。変更するとゲームが再起動します。

4. Fast Loading。ディスクのデータを等倍速の4倍で読みます。CD/CDZ がオンでもオフでも使えます。ディスクの音楽は通常の速さのまま再生されます。動作確認は UniBIOS でのみ行っています。オンにしてゲームの動作がおかしくなったら、まずオフにしてください。初期設定はオンです。実機と同じ読み込みにするにはオフにしてください。CD/CDZ がオフなら初代 Neo Geo CD と同じ等倍速、オンなら CDZ と同じ2倍速で読みます。プロセッサも実機の速さにするには、CPU Overclock を 12 MHz (original) のままにします。変更するとゲームが再起動します。

5. CPU Overclock。カートリッジ版コアと同じです。ディスクでは、読み込みの一部をプロセッサー自身が処理するので、読み込みも少し短くなります。ただし、合わないゲームもあります。Pulstar は 12 MHz より速くすると効果音が鳴らなくなるので、12 MHz で遊んでください。

6. Lid Open。本体のふたです。ゲーム中にディスクを交換するときに使います。オンにして、Core Settings の Disc の項目で別のディスクの `.cue` を選び、オフに戻してください。本物のネオジオCDと同じように、本体はふたが開いて閉じたことを検知し、ドライブが新しいディスクを読みます。その後の動作は BIOS とゲームしだいです。コアを開くたびにオフに戻ります。

7 から 16 の項目は、PAL Output、320/304 H Video Output、Video Scaler output、Screen X Position、Screen Y Position、Stereo Mix、Mute、ADPCM-A Channel、L/R Buttons、Turbo Rate です。内容は前述のとおりですが、ディスクでは2点が異なります。Stereo Mix はディスクの音楽も混ぜます。一方、Mute はディスクの音楽をそのまま鳴らします。また、ネオジオCDには長いサンプル音声がないので、Mute の B は効果がありません。

## カートリッジのゲーム

コアは、`Assets/ng/common/` の中にある Darksoft 形式の復号済み ROM ファイルのフォルダーを1本のゲームとして読み込みます。Neo Geo Overdrive コアが使うフォルダー、および MiSTer の Neo Geo コアが受け付ける展開済みの Darksoft フォルダーと同じものです。ファイルに拡張子はありません。

| ファイル | 中身 |
|---|---|
| `prom` | 68000 のプログラム |
| `prom1` | プログラムの残りの部分。これがあるゲームのみ |
| `srom` | ゲームのテキストレイヤー |
| `m1rom` | Z80 のサウンドプログラム |
| `vroma0` | サウンドのサンプル |
| `crom0` | スプライト |

### フォルダー名

コアのゲーム一覧の各ゲームは、`Assets/ng/uniplexed.NeoMillie/` にあるゲーム名の JSON ファイルです。クローンのセット（別の版、ブートレグ、ハック）はその中の `_alternatives/` フォルダーにあり、Pocket ではフォルダーとして表示されます。テキストエディターで開くと、`data_path` がそのゲームが想定するフォルダー名、`data_slots` が読み込むファイルの一覧です。フォルダー名はセットの短い名前で、たいていは MAME の名前と同じです。

| ゲーム | フォルダー |
|---|---|
| Metal Slug | `mslug` |
| Metal Slug X | `mslugx` |
| Metal Slug 3 | `mslug3` |
| The King of Fighters '98 | `kof98` |
| Garou - Mark of the Wolves | `garou` |

SD カードは次のようになります。

    Assets/ng/common/
        uni-bios_4_0.rom
        000-lo.lo
        sfix.sfix
        mslug/
            prom  srom  m1rom  vroma0  crom0
        mslug3/
            prom  prom1  srom  m1rom  vroma0  crom0

一覧には、フォルダーがカードにあるかどうかに関係なく、コアが対応するすべてのゲームが表示されます。フォルダーがない、またはファイルが足りないゲームを起動すると、Pocket はファイルのないスロット名を示すエラーで止まります。`PROG` は `prom`、`PROG1` は `prom1`、`SROM` は `srom`、`MROM` は `m1rom`、`VROM` は `vroma0`、`CROM` は `crom0` です。

### 持っているゲームだけを表示する

カードにあるゲームだけを表示するには、コアの zip がカードのルートに置く `uniplexed-NeoMillie-games.py` を実行します。Python 3.8 以降が必要です (Windows ではコマンドが `python` ではなく `py` の場合があります)。カードのルートで次を実行します。

    python uniplexed-NeoMillie-games.py

ファイルが足りないゲームの JSON をカードのルートの `uniplexed-NeoMillie-hidden/` に移し、一覧に残るゲームの数を表示します。ゲームを追加したら、もう一度実行してください。ファイルがそろったゲームは一覧に戻ります。新しいバージョンのコアをカードに展開すると一覧はすべて元に戻るので、アップデートの後にも実行してください。0.6.1 以前で保存したクローンのセットのメモリーカードも、Pocket が今探す `_alternatives/` に移します。すべてのゲームを再び表示するには次を実行します。

    python uniplexed-NeoMillie-games.py --all

### コアが読めるファイルと、先にツールが必要なもの

| 持っているゲーム | そのままカードに置く | 先にツールを使う | 理由 |
|---|---|---|---|
| Darksoft のフォルダー | はい | 任意: ゲームプラグインか変換ツールで `.mlz` ファイルを作ると、容量が小さくなります | |
| Darksoft の `.zip` ファイル | いいえ | 変換ツールかゲームプラグインで `.mlz` または `.neo` ファイルを作る | コアが読むのはファイルで、zip の中身は変換ツールを通します |
| `.mlz` | はい | 変換ツールかゲームプラグインで作る | |
| 変換ツールで作った `.neo` | はい。ゲーム一覧の設定が正確に入っている場合に限る | | |
| 他のツールで作った `.neo` | 復号済みならはい。ファイルのヘッダーの設定を使う | 任意: 変換ツールかゲームプラグインでゲーム一覧の設定を追加する | ヘッダーで区別できるのは大半のゲームで、全部ではない (後述) |
| MAME の `.zip` セット | いいえ | 変換ツール。lithogen のインストールが必要 (後述) | セットごとにゲームがチップごとのファイルに分かれ、多くは暗号化されている |
| 暗号化された `.neo` ファイル | いいえ | なし: lithogen で MAME の zip から始める | 復号には領域全体が一度に必要で、PC で一度だけ行う |
| MiSTer や NeoSD 用のファイル | | `--format neo` を付けた変換ツールで、上のどれからでも作る | `.mlz` は NeoMillie 独自の形式 |

### MAME のセット

NeoMillie Converter は MAME の zip を扱えます。読み込みには [lithogen](https://github.com/carmiker/lithogen) を使います。lithogen は無料のツール (BSD ライセンス) で、セットを復号して1つの `.neo` ファイルにします。変換ツールはその `.neo` を、ほかのゲームと同じように `.mlz`、`.neo`、Darksoft のフォルダーのいずれかにします。lithogen は自分でインストールしてください。CHD ディスク用の chdman と同じ扱いです。Cartridges タブの *Tools* 欄に、変換ツールが lithogen を見つけた場所が表示されます。見つからないときは、その旨と入手先が表示され、*Locate…* で lithogen を指定できます。スクリプトでは `--lithogen PATH` で同じ指定ができます:

    python cart_convert.py "MAME の romset へのパス" DEST --lithogen lithogen へのパス

Puzzle De Pon! R! のように親の zip が必要なクローンは、同じ場所にある zip の中から親を探します。

ゲームプラグインは MAME の zip を変換できません。pupdate と Pocket Sync はプラグインをサンドボックスの中で動かし、そこからは別のプログラムを起動できないためで、lithogen は別のプログラムです。MAME の zip には NeoMillie Converter を使ってください。

lithogen を自分で実行し、できた `.neo` ファイルを `Assets/ng/uniplexed.NeoMillie/` にコピーするか、ゲームプラグインか変換ツールで圧縮することもできます:

    lithogen -o out/ "MAME の romset へのパス"

lithogen 0.1.0 は 170 個の MAME の zip でテストされています:

- 157 個が `.neo` ファイルになり、同じゲームについて他のツールが作ったファイルと同一でした。そのうち 8 個 (暗号化されたものを含む: The King of Fighters '97 と '99、Garou、Metal Slug と Metal Slug 5、SNK vs. Capcom、NAM-1975、Puzzle De Pon! R!) は Pocket でテストされています。
- 12 個は lithogen が対応していないセットのためスキップされました。その大半はホームブリューです。
- Puzzle De Pon! R! は親の zip を `-p` で指定する必要があります:
  `lithogen -p puzzledp.zip -o out/ puzzldpr.zip`.
- Super Bubble Pop は間違ったプログラムで出力され、動きません。

lithogen の不具合は作者に報告してください。

### 1ゲーム1ファイル: `.mlz` と `.neo`

ゲームは、チップごとのファイルを入れたフォルダーの代わりに、1つのファイルにすることもできます。種類は2つあります。

- `.neo`: ゲーム全体を圧縮せずに1つのファイルにしたもので、MiSTer と同じ構成です。
- `.mlz`: 同じゲームを [MillieLZ](https://github.com/uniplexed/millielz) で圧縮したものです。サイズが小さく、コアが読み込みながら展開します。

どちらもファイル1つだけで動きます。Darksoft のフォルダーに入ったゲームは、これまでどおり動きます。Pocket が読み込みバーを出してファイルを読み込み、そのあとコアがゲームを展開する間、コア自身のバーを表示します。

コアのメニューから別のゲームを選べます。

これらのファイルは NeoMillie Converter の Cartridges タブで作ります。Darksoft のフォルダー、Darksoft の `.zip` セット、MAME の zip (lithogen のインストールが必要)、`.neo`、`.mlz` ファイルを読み込めます。*Add folder…* は、フォルダーの下の階層にあるゲームも見つけます。`prom` と `crom0` があるフォルダーは1つのゲームとして扱い、探索はそこで止まります。このタブのボタンとオプションは Discs タブと同じで、選択肢が1つ増えています。形式です。

- *Compressed (.mlz)* (初期設定)
- *One file (.neo)*
- *Darksoft folder* (`.neo` や `.mlz` をチップごとのファイルに戻すとき)

*SD card layout* をオンにした場合は、SD カードのルートを選びます。`.mlz` と `.neo` は `Assets/ng/uniplexed.NeoMillie/` に、Darksoft のフォルダーは `Assets/ng/common/<set>/` に入ります。

ゲームが一覧にある場合、ファイル名は `Metal Slug - Super Vehicle-001` のような一覧のタイトルになります。ない場合は、フォルダー名またはファイル名になります。FAT と exFAT で使えない文字は空白になります。その結果、同じ名前が2つになるときは、セット名を角かっこで付け足します。名前はダブルクリックで変更できます。

Metal Slug 5 のように、動かすのに専用の設定が必要なゲームがあります。変換ツールはその設定をファイルに書き込みます。ゲームは一覧にある名前で判別し、ファイルが別の名前の場合は ROM の中のカタログ番号で判別します。行に *done, not in the game list* と出たときは、変換はできていますが設定が付いていないため、設定の要らないゲームだけが動きます。

各ファイルはいったん一時的な名前で書き込み、読み直して元のファイルと照合してから、正式な名前に変えます。エラーが起きた場合や *Cancel* を押した場合も、書き出し先には完成したファイルだけが残ります。書き出し先にすでにあるゲームは、*Overwrite* がオンでない限りスキップします。元のファイルは読み取るだけです。変換ツールは一度に1本のゲームだけをメモリーに置き (最大で約 100 MB)、その各部分を並列に圧縮します。

スクリプトでも同じことができます。

    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]

MAME のセットと暗号化された `.neo` は読み込めません ([MAME のセット](#mame-のセット) を参照)。Darksoft のフォルダーにするときは、形式に `darksoft` を指定し、DEST にはゲームを入れるフォルダー (カードでは `Assets/ng/common`) を指定します。

### 他のツールで作った `.neo` ファイル

他のツールで作った `.neo` は、そのまま動きます。`Assets/ng/uniplexed.NeoMillie/` にコピーして選んでください。次の 2 つの条件を満たす必要があります:

- データが復号済みであること。MiSTer や NeoSD が使う形式です。暗号化されたデータが残っているファイルは動きません。
- コアのサイズの範囲内であること: プログラム 9 MB、fix ROM と Z80 ROM がそれぞれ 512 KB、サウンド 16 MB (ADPCM-A と B の合計)、グラフィック 64 MB。

lithogen で作った 8 個のファイル ([MAME のセット](#mame-のセット) に一覧あり) と、Geolith のセットから作った 3 個 (SMA なしの The King of Fighters 2000 と Metal Slug 3、および Ghost Pilots) が Pocket でテストされています。

コアは、ファイルのヘッダー (カタログ番号、サイズ、名前) から各ゲームの保護の設定を読み取ります。これは MiSTer と同じです。MiSTer の表にないファイルも扱えます。SMA チップのないバージョンの Metal Slug 3 と The King of Fighters 2000、韓国版の The King of Fighters '99、9 MB の SVC Chaos PCB セットです。ヘッダーにカタログ番号がない場合は、コアがプログラムから読み取ります。

制限は 2 つあります:

- ヘッダーで識別できない保護を持つハック、海賊版、プロトタイプは動かないことがあります。
- Fatal Fury 3、Real Bout Fatal Fury 2、The King of Fighters '96 AES、'97、'98 AES、2001 AES、Ninja Combat には、実機のカートリッジにあってヘッダーが示さないグラフィックの待機があります。そのため、これらのファイルは MiSTer と同じく待機なしで動きます。The King of Fighters '97 は、この方法で Pocket で普通に遊べました。

変換ツールは、そのようなファイルにゲーム一覧の正確な設定を追加できます。セットの名前を指定してください:

    python cart_convert.py "game.neo" DEST --format neo --set kof97

ゲームプラグインも、`kof97.neo` のようにセット名のついた `.neo` を圧縮するとき同じことをします。lithogen はこの名前を付けます。

### ファイルを他の場所で使う

変換ツールか `cart_convert.py` で作った `.neo` は、他の `.neo` ファイルと同じ構造です。NeoMillie は設定をヘッダーの一部に保存しますが、MiSTer はその部分を読みません。これらのファイルは MiSTer や NeoSD ではテストされていません。

`.mlz` は NeoMillie だけが読み、ゲームプラグインは `.mlz` ファイルを作ります。他の機器向けのファイルを作るには、変換ツールか `--format neo` を付けたスクリプトを使ってください。どちらも `.mlz` を `.neo` に戻せます:

    python cart_convert.py "game.mlz" DEST --format neo

## ディスクイメージ

コアが読めるのは、1つの `.bin` または `.mlcd` を指定した1つの `.cue` で、トラックの種類は `MODE1/2352` と `AUDIO` です。

それ以外の形式は、各[リリース](https://github.com/uniplexed/neomillie/releases)に添付されている NeoMillie Converter の Discs タブで先に変換してください。ゲーム用の Cartridges タブは、[1ゲーム1ファイル](#1ゲーム1ファイル-mlz-と-neo)で説明しています。変換ツールが読める形式は次のとおりです。

- BIN、ISO、WAV ファイルを使う `.cue`。ファイルはトラックごとでも、複数のトラックで共有していてもかまいません。ビッグエンディアンの音声 (`MOTOROLA`) や、MP3、OGG、FLAC、APE、Opus の音声も読めます。
- CloneCD (`.ccd` とその `.img`)、Alcohol 120% (`.mds` とその `.mdf`、バージョン 1)、Nero (`.nrg`)、DiscJuggler (`.cdi`、バージョン 2、3、3.5)
- CHD (`.chd`)

変換ツールは元のファイルを変更せずに読み取り、ディスクごとに、1つの CUE と1つの BIN を入れたフォルダーを書き出します。各ディスクはいったん一時的な名前で書き込み、完成してから正式な名前に変えます。そのため、書き出し先には完成したディスクだけが並びます。書き出し先にすでにあるディスクは、上書きを指定しない限りスキップします。`MODE2` のトラックと、複数のセッションを持つディスクは受け付けませんが、ネオジオCDのゲームはどちらも使っていません。

ウィンドウで *Compressed* をオンにするか、スクリプトで `--mlcd` を指定すると、各ディスクは BIN の代わりに1つの `.mlcd` になります。測定した3枚のディスクは、元のサイズの半分から3分の2になりました。音楽も、ゲームが読むデータも、すべて保たれます。Fast Loading は BIN と同じように使えます。変換ツールはまず BIN を書き出してから圧縮し、`.mlcd` を1セクターずつ BIN と照合してから BIN を削除します。そのため、ディスクの変換中は、書き出し先に両方が入る空き容量が必要です。`.mlcd` を読めるのは NeoMillieCD コアだけです。ほかのコアやエミュレーターには BIN を残しておいてください。

この圧縮には [MillieLZ](https://github.com/uniplexed/millielz) を使っています。Pocket の FPGA コアのために私たちが作ったもので、ほかのコアでも使えます。

### ウィンドウ

お使いのシステム用の zip をダウンロードして、展開してください。

| システム | ファイル |
|---|---|
| Windows x64 | `NeoMillie-Converter-windows-x64.zip` |
| macOS (Apple Silicon) | `NeoMillie-Converter-macos-arm64.zip` |
| Linux x64 | `NeoMillie-Converter-linux-x64.zip` |

どのプログラムも PyInstaller でビルドしたもので、Python のインタープリター、ウィンドウを描く Tcl/Tk、そして Python が使う zlib などのライブラリを中に含んでいます。Linux 版には、ウィンドウに必要な X11、fontconfig、FreeType のライブラリも入っています。ダウンロードしたまま使えるため、zip の大きさは 7 から 9 MB になります (スクリプトだけなら 56 KB です)。ffmpeg と chdman は別にダウンロードします。[ffmpeg と chdman](#ffmpeg-と-chdman) を参照してください。中に含まれるものすべてのライセンスは、各 zip の `THIRD-PARTY-LICENSES.txt` にあります。

プログラムは署名なしです。初回は Windows SmartScreen が確認を求めるので、*More info* を選び、次に *Run anyway* を選んでください。macOS では、アプリを一度開き、確認できないというメッセージを閉じてから、システム設定のプライバシーとセキュリティで *Open Anyway* を選んでください。Intel 搭載の Mac では、下のスクリプトを Python で使ってください。

#### 手順

1. プログラムを開き、*Discs* タブを選びます。最初、ウィンドウは空です。*Cartridges* タブには、ゲーム用の同じボタンとオプションがあります。

   ![空のコンバーターのウィンドウ](img/converter-step1-empty.png)

2. ディスクを追加します。*Add discs…* ではイメージファイル (`.cue`、`.chd`、`.ccd`、`.mds`、`.nrg`、`.cdi`) を選びます。*Add folder…* ではフォルダーを選ぶと、その中とサブフォルダーにあるディスクがすべて見つかります。ディスクごとに、名前、形式、状態を示す行ができます。名前は、SD カード上でディスクのフォルダーとファイルに付く名前で、ダブルクリックすると変更できます。*Remove* を押すと、選んだ行が一覧から外れます。
3. *Browse…* でディスクの書き出し先を選びます。*SD card layout* をオンにした場合は SD カードのルートを選びます。各ディスクは、コアが探す場所である `Assets/ngcd/common/` に入ります。オフの場合は、選んだフォルダーにディスクが入ります。書き出し先にすでにあるディスクは、*Overwrite* がオンでない限りスキップします。*Compressed (.mlcd, NeoMillieCD core only)* をオンにすると、上で説明したとおり、BIN の代わりに `.mlcd` を書き出します。

   ![4枚のディスクを追加し、書き出し先を SD カードにした状態。CHD の1枚は chdman が必要](img/converter-step2-added.png)

4. 状態の列を確認します。*needs chdman* や *needs ffmpeg* と表示されたディスクは、そのプログラムを待っています。プログラムをインストールするか ([ffmpeg と chdman](#ffmpeg-と-chdman) を参照)、*Tools* 欄でそのプログラム名の横にある *Locate…* を押して、プログラムを選んでください。ディスクは *pending* になります。

   ![chdman の場所を指定した後。すべてのディスクが変換待ち](img/converter-step3-tools.png)

5. *Convert* を押します。*Disc* のバーは変換中のディスクの進み具合を、*Total* のバーは一覧全体の進み具合を示します。*Cancel* を押すと止まります。変換中だったディスクはまるごと取り除かれ、変換済みのディスクはそのまま残ります。

   ![2枚の変換が終わり、3枚目を変換中](img/converter-step4-converting.png)

6. すべての行が *done* になれば、ディスクの準備は完了です。ディスクごとに1つのフォルダーがあり、それぞれに `.cue` が1つと、`.bin` か `.mlcd` が1つ入っています。SD カードを Pocket に入れ、CD版コアの Core Settings を開き、Disc の項目でディスクの `.cue` を選びます。失敗したディスクは、その行に理由が表示されます。ほかのディスクの変換はそのまま続きます。

   ![すべてのディスクの変換が完了](img/converter-step5-done.png)

ウィンドウは、書き出し先、*SD card layout* と *Compressed* のオンとオフ、ffmpeg と `chdman` の場所を記憶します。

### スクリプト

`NeoMillie-Converter-python.zip` には、同じ変換ツールが Python スクリプトとして入っています。Python 3.8 以降があれば、どのシステムでも使えます。

    python cd_convert.py SOURCE... DEST [--name NAME] [--overwrite] [--mlcd]
    python cart_convert.py SOURCE... DEST [--format mlz|neo|darksoft] [--overwrite]
    python converter_gui.py

SOURCE は、ディスクイメージかフォルダーです。コアの配置に合わせるには、DEST を `<SD card>/Assets/ngcd/common` にします。各ディスクの名前は、イメージの名前の最初の括弧より前の部分です。たとえば `Metal Slug (1996)(SNK)(Jp-US)[!]` は `Metal Slug` になります。`--name` を使うと、1つのディスクの名前を指定できます。Linux では、ウィンドウを使うためにディストリビューションの `python3-tk` が必要な場合があります。

### ffmpeg と chdman

どちらも別にダウンロードするものです。変換ツールは、それぞれをまず変換ツールと同じ場所で、次に PATH の通った場所で探します。ウィンドウでは *Locate…* で場所を指定できます。

| 用途 | Windows | macOS | Debian と Ubuntu |
|---|---|---|---|
| 圧縮音声: ffmpeg | `winget install Gyan.FFmpeg` | `brew install ffmpeg` | `sudo apt install ffmpeg` |
| CHD: chdman | [MAME](https://www.mamedev.org/) の `chdman.exe` | `brew install rom-tools` | `sudo apt install mame-tools` |

## 読み込み時間と速度

ディスクの読み込み時間は、3つの設定で変わります。次の表は、The King of Fighters '99 の7回の読み込みの合計で、1台の Pocket でコア自身が計測した値です。

| CD/CDZ | Fast Loading | CPU Overclock | 7回の読み込み |
|---|---|---|---|
| Off | Off | 12 MHz | 66.3 秒 |
| On | Off | 12 MHz | 38.4 秒 |
| Off | On | 12 MHz | 27.8 秒 |
| On | On | 12 MHz | 27.8 秒 |
| On | On | 16 MHz | 24.5 秒 |
| On | On | 24 MHz | 23.6 秒 |

Fast Loading は初期設定でオンです。最も時間を短縮できます。実機と同じ読み込みにするには、オフにして CD/CDZ で本体を選んでください。CPU Overclock は読み込みにはわずかしか効かず、主な用途は負荷の高い場面での処理落ちの軽減です。12 MHz が実機の速さです。

## セーブデータ

| コア | セーブ | SD カード上のファイル |
|---|---|---|
| カートリッジ | メモリーカード。ゲームごとに1つ | `Saves/ng/uniplexed.NeoMillie/`。ゲームの名前に `.sav` をつけたファイル。クローンのセットはその中の `_alternatives/` |
| カートリッジ (MVS モード) | バックアップRAM。基板の設定、ハイスコア、集計 | `Saves/ng/common/backup.bak` |
| CD | メモリーカード。すべてのディスクで1つ | `Saves/ngcd/common/uni-bioscd.sav` |

Pocket がこれらのファイルを書き込むのは、Quit を選んだとき、スリープに入るとき、Pocket のメニューから電源を切るときです。コアは Reset Core のときにも書き込みます。それまでは、ゲーム内でセーブしても、データは本体のメモリーにあるだけです。

Neo Geo Overdrive コアのセーブデータは、このコアでは読み込めません。変換ツールもありません。

### セーブステート

どちらのコアも Pocket 本体のセーブステートに対応しています。Pocket のメニューで Save State を選ぶとゲームをその場で保存でき、Load State でその場面に戻れます。ステートにはゲーム名が付きます。CD版コアでは、Disc の項目で選んだディスクの名前になります。

ステートの保存と読み込みの間、ゲームは止まります。CD版コアのステートは、テストしたゲームでは 3 から 3.6 MB で、保存や読み込みには少し時間がかかります。ディスクの音楽はいったん止まって、あとで戻ります。カートリッジ版コアのステートははるかに小さくなります。0.6.2 で作ったステートは 0.6.3 で読み込めます。0.6.1 で作ったステートは、0.6.2 以降では読み込めません。

ステートが持っているのは本体の状態で、SDカードのファイルはそのままです。同じゲームで、CD版コアでは同じディスクで読み込んでください。ゲーム自身のセーブは、前述のとおり書き込まれます。

## 故障に見えるゲームの動作

CD版の Fatal Fury 3 では、対戦の最初の "Fight" の直後に1秒近く画面が暗転し、ラウンドが終わるときにも少し短く暗転します。これはゲーム自身の動作です。実況の音声をキャラクターの音声に入れ替えるためにプロセッサーが4分の1メガバイトをコピーしており、その間ゲームが映像を消しています。実機でも同じ時間がかかります。CPU Overclock を 24 MHz にすると、このコピーも暗転も短くなります。

UniBIOS の SYSTEM の項目は、本体の種類を表示し、変更もできます。これらのコアでは、本体の種類はカートリッジでは AES/MVS から、ディスクでは CD/CDZ から決まります。

AES/MVS、Region、CD/CDZ、Fast Loading、CPU Overclock を変更するとゲームが再起動しますが、これは設定を反映するための動作です。

## 困ったとき

| 見られる症状 | 確認すること |
|---|---|
| CD の BIOS が、ディスクがないと表示する | `.cue` が、同じフォルダーにある、綴りも同じ `.bin` をちょうど1つだけ指定している。トラックが `MODE1/2352` または `AUDIO` である。`WAVE` ファイル、複数の `FILE` 行、`MODE1/2048` を含む CUE には、[変換ツール](#ディスクイメージ)が必要です |
| Fast Loading をオンにすると、ディスクの読み込みが止まる、または動作がおかしくなる | Fast Loading をオフにして、もう一度試す |
| カートリッジのゲームがファイルのないスロットのエラーで止まる | `Assets/ng/common/` にあるそのフォルダーが、一覧の求める名前で、[カートリッジのゲーム](#カートリッジのゲーム)にあるすべてのファイルを含んでいる |
| メニューからカートリッジのゲームを変えたあと、読み込みバーの途中で止まる | Quit を選んで、もう一度ゲームを開いてください |
| セーブデータが消えた | Quit を使わずにコアを終了した。[セーブデータ](#セーブデータ)を参照 |
| カートリッジで Region が効かない | UniBIOS が必要 |
| 画面の左または右が欠ける | 320/304 H Video Output をオンにするか、Screen X Position で動かす |

そのほかの場合は、[github.com/uniplexed/neomillie](https://github.com/uniplexed/neomillie/issues) で issue を作成し、コア、バージョン、BIOS、ゲーム、設定を書いてください。

コアの作りについては、[architecture.md](architecture.md) (英語) を参照してください。
