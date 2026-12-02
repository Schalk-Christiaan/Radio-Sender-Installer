# Radio Orania Sender Installer

An installer and control panel for an unattended Debian radio-to-FM sender. This glossary covers terms specific to the project's own vocabulary — general programming or Linux concepts don't belong here.

## Language

**Beheerpaneel-skerm** (dashboard):
The optional full-screen, auto-refreshing terminal UI (`templates/radio-dashboard.sh`) that appears on login for the `radio-admin` user, either via SSH or the physical console.
_Avoid_: TUI, control panel screen (in English contexts, keep the Afrikaans term — it's what the code and README use).

**BEHEER** (dashboard tab):
The dashboard tab holding the day-to-day radio actions — Begin, Stop, Herbegin, Monitor, Media, Rugsteun. The default tab shown when the dashboard opens.
_Avoid_: RADIO/BEHEER (an earlier working name; the shipped tab label is just BEHEER).

**INLIGTING** (dashboard tab):
The dashboard tab holding live system readouts (network buffer, data usage, CPU load, memory, temperature — collectively "STELSEL") plus Logs.

**INSTELLINGS** (dashboard tab):
The dashboard tab holding configuration changes — stream URLs, station name, ALSA device, buffer size, color scheme, software updates.
_Avoid_: Settings (in English contexts, keep the Afrikaans term).

**GEVAARLIK** (dashboard tab):
The dashboard tab holding destructive/sensitive actions — revealing stored passwords, uninstalling the whole installation. Reached the same way as any other tab, with no extra gate; the actions inside it each keep their own confirmation prompt.

**STELSEL**:
The live system readouts (network buffer, data usage, CPU load, memory, temperature) shown on the INLIGTING dashboard tab. Not a tab itself, and not always-visible — it only refreshes while INLIGTING is the active tab.

**TOETS** (dashboard tab):
The dashboard tab holding fault-injection tests (simulated source/internet loss, a service-crash test, ntfy-notification and soundcard checks) used to verify failover behavior without a real outage.

**Aktiewe Bron** (active source):
Whichever of the primary stream, backup stream, or local noodmusiek is actually on-air at a given moment, as tracked by `active_source` and reported by `radioctl status`. Distinct from which sources are merely *configured*.

**Noodmusiek**:
The local music/sweeper fallback that plays when both the primary and (if configured) backup streams are unreachable or silent.

## Status

- 2026-11-17: main ecf98d9 gepush (watchdog, status --kv, Modem-kaartjie). NOG NIE op sender nie: `echo N | sudo radioctl update` net met Schalk se go.
- 2026-12-02: privaat lyn: sender enp1s0 18.0.3.6/24 gw 18.0.3.1 (dra ook internet), ateljee 18.0.3.5 (staties). Dwaal-dhcpcd en root `http.server :8099` op sender gestop, /root/logs geskrap. NetBird-DNS bly (Schalk se besluit).
- Fase 1 ateljee-harbor gebou + plaaslik getoets (ONGECOMMIT, wag vir Schalk). Nuut: poortbotsing-wag in `scripts/liquidsoap.sh` (harbor-poort = Icecast/File Browser/besette poort => weier).
- BUTTM-instelling: Ogg FLAC 44.1 kHz stereo 16-bit na 18.0.3.6 (nooit NetBird-IP: FLAC oor 4G ~10 GB/dag). Ontplooi met `STUDIO_HARBOR_ALLOW "18.0.3.5"`.
- Toets: houer `liq-toets` (/w is 'n KOPIE, `podman cp` ná wysigings; geen python). Scratchpad: `randgevalle.sh` (hele randgeval-suite), `harbor-proef.sh` (af-lug ontvanger poort 8011, FLAC-opname).
- Volgende: randgevalle.sh-uitslae nagaan; dan met Schalk se go harbor-proef.sh op sender + BUTTM-proef.

