# Radio Orania Sender Installer

'n Debian-installer vir 'n radiosender: speel 'n internetstroom, skakel outomaties na noodmusiek by wegval.

![Beheerpaneel-skerm](docs/images/beheerpaneel-go.png)

*Nuwe beheerpaneel (Go + Bubble Tea, prototipe in `dash/`). Proef: `cd dash && go run . -f voorbeeld.kv`*

---

## Kenmerke

* Internetstroom-afspeling, met opsionele rugsteun-stroom voor noodmusiek
* Outomatiese failover (ook by stilte/"dooie lug", nie net ontkoppeling) en terugskakeling
* Klankvlak-egalisering en begrensde skok-buffer teen FM-vertraging
* ALSA-klankuitset, Systemd-diens as toegewyde onbevoorregte gebruiker
* File Browser vir media, ntfy-kennisgewings
* `radioctl` CLI en opsionele beheerpaneel-skerm
* Debian 13, eenvoudige installasie

---

## Hoe dit Werk

```mermaid
flowchart TD
    subgraph INTERNET["Internet (ethernet, of 4G-modem as rugsteun)"]
        H["Hoofstroom"]
        R["Rugsteun-stroom<br/>(opsioneel)"]
    end

    H --> BH["Skok-buffer<br/>vul 10s vooraf, maks 20s,<br/>spoed hoogstens ±1%"]
    R --> BR["Skok-buffer"]
    BH --> SH["Stilte-wag<br/>stilte langer as 20s = bron weg"]
    BR --> SR["Stilte-wag"]

    M["Musiek + Sweepers<br/>(plaaslike vouers)"] --> N["Noodmusiek"]
    NK["Ingeboude noodklank<br/>(as die vouers leeg is)"] -.-> N

    SH --> SW{"Skakelaar<br/>eerste beskikbare wen,<br/>2s oorvloei"}
    SR --> SW
    N --> SW
    OV["radioctl / beheerpaneel<br/>(dwing 'n bron)"] -.-> SW

    SW --> NORM["Klankvlak-egalisering"]
    NORM --> ALSA["ALSA → klankkaart → FM-sender"]
    NORM --> ICE["Icecast /monitor<br/>(luister via netwerk)"]
    SW -.-> AS["active_source-lêer<br/>→ status, beheerpaneel, ntfy"]
```

Volgorde by die skakelaar: hoofstroom, dan rugsteun-stroom, dan noodmusiek (of andersom as die rugsteun as primêr gekies is). Sodra 'n hoër bron weer stabiel is, skakel dit outomaties terug.

Elke bron word deurlopend vir stilte gemonitor: "dooie lug" (bv. 'n koderfout) veroorsaak dieselfde oorskakeling as 'n regte ontkoppeling. Kort pouses in praatprogramme (onder die stilte-drempel) bly op die lug. `radioctl status` en die beheerpaneel-skerm wys watter bron werklik op die lug is.

Agter die skerms:

```mermaid
flowchart LR
    RO["radio-orania.service<br/>(Liquidsoap, gebruiker radio-orania)"]
    NW["radio-network-watchdog<br/>ethernet ↔ modem"]
    NT["radio-notify<br/>ntfy-kennisgewings"]
    TM["Herbegin-timer<br/>(daagliks, opsioneel)"]
    CTL["radioctl"] --> RO
    DASH["Beheerpaneel (radio-admin, tty1)"] -->|sudo| CTL
    NW -.->|internet| RO
    RO -->|active_source| NT
    TM --> RO
```

Elke bron word deurlopend vir stilte gemonitor — "dooie lug" (bv. 'n koderfout) veroorsaak dieselfde outomatiese oorskakeling as 'n regte ontkoppeling. `radioctl status` en die beheerpaneel-skerm wys watter bron werklik op-lug is.

### Waarom FM-vertraging oor tyd kan opbou

Netwerkstroom en klankkaart loop nie op dieselfde klok nie — 'n klein verskil bou oor ure/dae op tot 'n merkbare FM-vertraging (herbegin stel dit weer op nul). 'n Begrensde skok-buffer ("Maksimum stroom-buffer", instelbaar via Instellings of `radioctl set STREAM_BUFFER_MAX <sekondes>`) laat Liquidsoap die spoed met hoogstens 1% aanpas (onhoorbaar, toonhoogte bly dieselfde vir die oor) en net as dit nie genoeg is nie 'n bietjie oudio val sodra die maksimum oorskry word, i.p.v. onbeperk op te bou.

---

## Vereistes

* Debian 13 (installer waarsku, blokkeer nie noodwendig, op ander weergawes)
* Internetverbinding
* ALSA-versoenbare klankkaart
* Root-toegang

---

## Installasie

```bash
curl -L https://github.com/Schalk-Christiaan/Radio-Sender-Installer/archive/refs/heads/main.tar.gz | tar xz
cd Radio-Sender-Installer-main
sudo bash install.sh
```

'n Gewone HTTP-aflaai - geen `git`, SSH-sleutel of GitHub-aanmelding ooit nodig nie.
Die installer stel self, agter die skerms, 'n git-koppeling op sodat `radioctl update`
later outomaties kan opdateer.

Verbose modus (volledige uitset per stap; `installer.log` kry dit in elk geval altyd):

```bash
sudo bash install.sh --verbose
```

Die installer word na `/opt/radio-orania/installer` gekopieer sodat `radioctl reconfigure`/`update` later sonder die oorspronklike kloon werk.

---

## Sekuriteit

* Radio-, File Browser- en kennisgewing-dienste loop as toegewyde, onbevoorregte gebruiker (`radio-orania`), nie root nie
* Gebruikersinvoer word gevalideer en veilig ge-kwoteer voor dit na konfigurasie-/stelsel-lêers geskryf word
* `environment.conf` en File Browser se `credentials.txt` is `chmod 600`

---

## Media Struktuur

```text
/opt/radio-orania/media
├── Musiek
└── Sweepers
```

---

## File Browser

Indien geaktiveer, bestuur media deur File Browser. URL/gebruiker/wagwoord in `/opt/radio-orania/filebrowser/credentials.txt`. 'n Herkonfigurasie skep nie 'n nuwe wagwoord of oorskryf bestaande gebruikers nie — die databasis word net by eerste installasie geskep.

---

## Kennisgewings (ntfy) en monitering (Beszel)

Die sender stuur self [ntfy](https://ntfy.sh)-kennisgewings (`radio-notify.service`) oor
dinge wat net hy kan sien. 'n Nuwe toestand moet 30s aaneen geld voor daar 'n
kennisgewing gaan, en boodskappe wat nie gestuur kon word nie (geen internet) word
gestuur sodra die verbinding terug is:

* Netwerk: oorgeskakel na die modem / terug op Ethernet, plus 'n herinnering elke
  `NOTIFY_MODEM_REMINDER` minute (verstek 60, 0 = af) solank dit op die modem bly
* Bron: rugsteun-stroom, noodmusiek, terug op die hoofstroom
* Radio-diens af / loop weer
* Diens begin (bv. ná 'n herlaai)

Instellings: `NTFY_URL` (volle topic-URL; leeg = af), `NTFY_TOKEN` (opsioneel, vir 'n
beskermde topic), `NOTIFY_MODEM_REMINDER` — almal via `radioctl set` of die
INSTELLINGS-oortjie. Toets met `radioctl test-notify`.

Die masjien self (aanlyn/af, CPU, geheue, skyf, temperatuur) word deur **Beszel**
dopgehou, apart van hierdie installer opgestel — Beszel se "af"-waarskuwing dek die
geval waar die sender heeltemal stil raak.

---

## `radioctl` Beheerpaneel

```text
radioctl dash                 Bring die beheerpaneel-skerm terug
radioctl status               Status van al die dienste, sender naam, stroom URL
radioctl start/stop/restart   Begin / stop / herbegin die radio-diens
radioctl logs [-f]            Onlangse logs (-f om te volg)
radioctl test-stream          Toets of die stroom URL bereikbaar is
radioctl media                File Browser toegangsbesonderhede
radioctl backup               Rugsteun van die mediavouer
radioctl monitor-url          Netwerk-URL om die op-lug mengsel te monitor
radioctl bufferstat           Regstreekse netwerk-buffer van die aktiewe bron
radioctl datausage            Data-verbruik vandag/maand (vnstat)
radioctl sysstats             CPU-las, geheue, skyfspasie, CPU-temperatuur
radioctl set <S> <W>          Verander 'n instelling (STREAM_URL, BACKUP_STREAM_URL,
                              MUSIC_WEIGHT, SWEEPER_WEIGHT, ALSA_DEVICE, VOLUME,
                              AUDIO_PORT, STATION_NAME, STREAM_BUFFER_MAX,
                              SILENCE_THRESHOLD, PRIMARY_SOURCE, PRIMARY_NETWORK,
                              NETWORK_FAILOVER_DELAY, NTFY_URL, NTFY_TOKEN,
                              NOTIFY_MODEM_REMINDER)
radioctl audio-ports           Lys elke aux-uitsetpoort met volume, demp en jack-status
radioctl passwords            Al die gestoorde wagwoorde
radioctl reconfigure          Loop die opstelling-assistent weer
radioctl update               Trek jongste weergawe en herinstalleer
radioctl uninstall            Verwyder die hele installasie

Foutsimulasie (sien "Toets-oortjie" hieronder):
radioctl test-source-status/-stop/-start <1|2>
radioctl test-internet-status/-block/-restore
radioctl test-service-crash
radioctl test-notify
radioctl test-soundcard
```

Vereis root (`sudo radioctl ...`): start, stop, restart, backup, set, passwords, reconfigure, update, uninstall, en die toets-opdragte wat werklik iets verander (test-source-stop/-start, test-internet-block/-restore, test-service-crash, test-soundcard).

---

## Beheerpaneel-skerm

Opsioneel: 'n volskerm, outomaties-vernuwende beheerpaneel wat verskyn by aanmelding (SSH of fisies op tty1). Loop as beperkte `radio-admin`-gebruiker met net `sudo`-toegang tot `radioctl`. Wagwoord eenmalig gewys tydens installasie, gestoor in `/opt/radio-orania/config/radio-admin-credentials.txt`.

STATUS (aktiewe bron, aanlyn-tyd, dienste, skyfspasie) bly altyd sigbaar. Daaronder wissel `◄`/`►` tussen ses oortjies; `[Q]` verlaat altyd na 'n gewone shell.

### Volskerm op die fisiese skerm

As die konsole (tty1) nie die skerm se volle breedte/hoogte gebruik nie (bv. 'n groot leë area, of stukkende/gestippelde teks), loop die konsole waarskynlik nie op die skerm se native resolusie nie. Stel dit via GRUB:

```bash
sudo nano /etc/default/grub
# GRUB_CMDLINE_LINUX_DEFAULT="video=1920x1080@60"
sudo update-grub
sudo reboot
```

Lettertipe verstel (opsioneel, kleiner lettertipe = meer inhoud pas): `sudo dpkg-reconfigure console-setup`.

### Aux-poort

BEHEER se "Aux-poort" wys elke fisiese klankuitsetpoort op die kaart (volume, demp-status, en - waar die hardeware dit ondersteun - of 'n kabel werklik ingeprop is), en laat jou een kies om te verstel. Let wel: nie elke gelyste poort dra werklik die radio se klank nie - in 2-kanaal-modus (die verstek) dra tipies net die hoofpoort ("Front") en die globale "Master"/"PCM"-vlakke enigiets; ander poorte (Surround/Center/LFE/Headphone) kan stil bly ongeag hul volume. `radioctl audio-ports` wys dieselfde lys op die opdraglyn. (`radioctl monitor-url` gee steeds die netwerk-URL om op-lug elders te monitor, bv. 'n blaaiser.)

### Oortjies

Genommer per oortjie, herbegin by 1 — tik die nommer, druk Enter (sien `docs/adr/0001-dashboard-single-screen-tab-navigation.md` vir ontwerp-agtergrond):

* **BEHEER** (verstek) — Begin, Stop, Herbegin, Monitor aan/af
* **INLIGTING** — stelsel-syfers (buffer, data, CPU, geheue, temperatuur), Logs, Media
* **INSTELLINGS** — stroom URL's, stasienaam, ALSA-toestel, musiek/sweeper-verhouding, kennisgewings (ntfy), stroom-buffer
* **ONDERHOUD** — Rugsteun, sagteware-opdatering, herkonfigurasie, kleurskema
* **GEVAARLIK** — wagwoorde wys, alles verwyder
* **TOETS** — foutsimulasie (sien hieronder)

Elke INSTELLINGS-wysiging pas dadelik toe en herbegin die diens waar nodig; dieselfde sleutels is ook direk via `radioctl set <SLEUTEL> <WAARDE>` verstelbaar.

### Toets-oortjie

Elke toets is omkeerbaar en raak nooit meer as nodig nie:

* **Bron 1/2: Simuleer wegval** — stop/begin die stroom se Liquidsoap-inset; forseer regte failover, plaaslik en omkeerbaar
* **Internet: Simuleer verlies** — blokkeer nuwe uitgaande verkeer (`iptables`), laat bestaande koppelinge deur; outo-herstel na 60s
* **Diens-crash toets** — SIGKILL die diens om `Restart=always` te toets (Y/N-bevestiging, veroorsaak regte onderbreking)
* **Kennisgewing-toets** — stuur een toets-kennisgewing na `NTFY_URL`, wys slaag/faal
* **Klankkaart-toets** — kort toon na die ALSA-toestel

---

## Logs

* Installer: `installer.log`
* Radio-diens: `journalctl -u radio-orania -f`
* File Browser: `/opt/radio-orania/filebrowser/filebrowser.log`

---

## Verwydering

```bash
sudo bash uninstall.sh
```

Bied eers aan om media na `.tar.gz` te rugsteun. Verwyder Radio Orania-, File Browser- en kennisgewing-dienste, outo-restart timer, `radioctl`/beheerpaneel-skerm, die `radio-admin`- en `radio-orania`-gebruikers, en alle data.

---

## Projek Status

### V1.0 — Voltooi

Installer, Liquidsoap-integrasie, outomatiese failover/herstel, File Browser, ntfy-kennisgewings, validasie, uninstaller, onbevoorregte diens-gebruiker, `radioctl`, beheerpaneel-skerm, ShellCheck CI.

### Beplan vir V1.1

Verdere hardening, service watchdog, File Browser wagwoord-reset.

---
