# Radio Orania Sender Installer

An installer and control panel for an unattended Debian radio-to-FM sender. This glossary covers terms specific to the project's own vocabulary — general programming or Linux concepts don't belong here.

## Gebruikers

Bevestig deur Schalk, 2026-12-02. Die dash se hoofskerm word vir persona 1 ontwerp.

1. **Operateur by die sender**: staan by tty1 omdat die radio stil is; min tegnies, onder druk. Wil weet: is dit op lug, wat is fout, watter knoppie.
2. **Schalk oor SSH**: kenner; onderhoud, instellings, logs, opdaterings. Wil spoed en elke opsie, ken die sleutels.
3. **Aanbieder in die ateljee**: kyk net of hul BUTT-stroom by die sender aankom ("Ateljee" op lug); verander niks.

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

- Sender: privaat lyn enp1s0 18.0.3.6/24 (dra ook internet), ateljee 18.0.3.5. main ecf98d9 + ee2607c gepush, NOG NIE op sender nie (net met Schalk se go).
- Ateljee-harbor (BUTTM, Ogg FLAC na 18.0.3.6:8010) gebou + plaaslik getoets; proef op sender wag vir go. Toets-houer `liq-toets` (/w is 'n KOPIE).
- Dash: Go + Bubble Tea prototipe in `../dash-prototipe` (nie git nie). Hoofskerm vir persona 1, logo net as alles werk, kaarte, GEBEURE, klankmeter, beskrywings per instelling, ateljee-instellings.
- Dash wag op `radioctl status --kv`-velde: level_db, on_air_since, now_playing, event=tyd|van|na|rede, studio=af|wag|lewendig, override.
- 2026-12-02: instellings-oudit: radioctl weier leë STUDIO_HARBOR_ALLOW met wagwoord; ALSA_DEVICE-wissel stel AUDIO_PORT terug; dash steek afhanklike instellings weg (ongecommit).
- Volgende: Schalk kyk na dash + radioctl-diff; dan radio.liq/status --kv-velde in liq-toets bou.
