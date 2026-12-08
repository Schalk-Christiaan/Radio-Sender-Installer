# Sender: spesifikasieblad

Ingesamel 2026-12-03 via `ssh sender` (net gelees) en foto's van die rak.

## Rekenaar (`radiooraniasender`)

| | |
|---|---|
| Moederbord | MSI H110M PRO-VH PLUS (MS-7A15), BIOS 1.70 (2017-04-21) |
| SVE | Intel Pentium G4400 @ 3.30 GHz, 2 kerne / 2 drade (Skylake) |
| Geheue | 4 GB RAM (3.8 GiB bruikbaar), 3.9 GiB swap |
| Berging | 256 GB SATA SSD (`sda`), 27% gebruik; USB-kaartleser (`sdb`) |
| Grafika | Intel HD Graphics 510 (ingebou) |
| Klank | Ingeboude Realtek ALC887-VD (HDA Intel PCH), 3.5 mm ongebalanseerd; HDMI 0-2 |
| Netwerk | `enp1s0` Realtek RTL8111 gigabit: privaat lyn 18.0.3.6/24 |
| | `enx344b50000000` USB-ethernet: 192.168.0.178/24 (internet) |
| | `wt0` NetBird (afstandtoegang) |
| USB | Logitech K120-sleutelbord; ZTE Vodafone mobiele modem (19d2:1405) |
| OS | Debian 13.7 (trixie), kern 6.12.107+deb13-amd64 |
| Sagteware | Liquidsoap 2.3.2+dev; `radio-orania` aktief |
| Lading | ~0.3-0.4 gemiddeld; 77 dae oppyd op 2026-12-03 |

## FM-sender

| | |
|---|---|
| Model | DB Broadcast (DB Elettronica, Padova) PM120/60 FM-sender |
| Ingange agter | 2x XLR (L/R gebalanseerd, in gebruik), BNC: MPX IN, SCA1, MPX OUT, AUX |
| Ander agter | SCA2/SCA3 (met ADJ), INTERLOCK, SYNCRO, REMOTE (D-sub) |
| Voorpaneel | DEV- en PWR-knoppe, staafmeter met keuse (FWD, REFL, Vpa, Ipa, DEV, L/R) |
| | LOCK, REM, STEREO; skakelaars MANUAL/REMOTE, MONO/STEREO |
| Frekwensie | Interne DIP-skakelaars |
| Toestand (foto) | ON, LOCK, STEREO, FWD aan; **PWR LIM aan** (sender beperk sy krag); VSWR af |

## Klankketting (nou)

ALC887 3.5 mm (ongebalanseerd) -> XLR L/R -> PM120 se interne stereo-enkodeerder.
Liquidsoap-verwerking: net `normalize()`; geen limiter of 15 kHz-filter nie.

## Oop vrae

- Het die PM120 'n interne limiter? Pre-emphasis op 50 µs? Hoe skakel jy na MPX IN? (handleiding nodig)
- Hoekom brand PWR LIM?
- 4 GB RAM en 2 kerne is genoeg vir Liquidsoap, maar knap vir Stereo Tool + Liquidsoap saam: meet eers.
