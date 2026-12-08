---
type: bash
standard: 8
kategorie: RadioOrania
tak: main
---
# Radio Orania Sender Installer

An installer and control panel for an unattended Debian radio-to-FM sender. This glossary covers terms specific to the project's own vocabulary — general programming or Linux concepts don't belong here.

## Doel
Onbewaakte Debian-sender wat 'n internetstroom na FM uitsaai, self oorskakel na rugsteun of noodmusiek en self herstel; beheer via radioctl en die beheerpaneel, ook vir 'n nie-tegniese operateur.

## Gebruikers

Bevestig deur Schalk, 2026-12-02. Die dash se hoofskerm word vir persona 1 ontwerp.

1. **Operateur by die sender**: staan by tty1 omdat die radio stil is; min tegnies, onder druk. Wil weet: is dit op lug, wat is fout, watter knoppie.
2. **Schalk oor SSH**: kenner; onderhoud, instellings, logs, opdaterings. Wil spoed en elke opsie, ken die sleutels.
3. **Aanbieder in die ateljee**: kyk net of hul BUTT-stroom by die sender aankom ("Ateljee" op lug); verander niks.

## Language

**Beheerpaneel-skerm** (dashboard):
The optional full-screen, auto-refreshing terminal UI (`dash/`, Go + Bubble Tea) that appears on login for the `radio-admin` user, either via SSH or the physical console.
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

- Sender: privaat lyn 18.0.3.6, ateljee 18.0.3.5; ateljee-harbor gebou, NOG NIE op sender nie (net met Schalk se go). SSH `ssh sender` werk (NetBird; eerste poging tel soms uit, tweede werk).
- Skedule: GEEN op sender nie (besluit 2026-12-03); `planne/skedule-pretoria-fm.md` = vervang. BUTT + radio.co doen Pretoria FM; dash-rooster nie nodig nie.
- Sender 2026-12-03: `PLAYLIST_RELOAD` 1000 -> 86400 (daagliks) lewendig toegepas + herbegin, gesond (`source=primer`). Rugsteun `*.bak-reload` in config/ en liquidsoap/ (mag weg). Repo: `scripts/setup.sh` verstek 86400, ongecommit.
- Sweepers-vouer op sender is leeg (`request.dynamic: Fetch failed` by elke herlaai).
- Dash: Go in `dash/` (bin/ gecommit, d8039cb). CLAUDE.md-byvoeging wag op Schalk se ja.
- Oop vraag: bereik ateljee-PC die sender oor die privaat lyn ook sonder internet? Is ntfy aan (NTFY_URL is gestel)?
**Laaste sessie:** 2026-12-03
**Volgende:** Schalk se go om ateljee-harbor op sender te ontplooi (volgorde ateljee > radio.co > rugsteun > noodmusiek); commit setup.sh/CONTEXT.md/plan.

**Outo:** 2026-12-08 sessie sonder /oorhandig; laaste versoeke: voeg dit by die repo by · ja stel dit op die sender in. gaan buttm automaties koppel? · gaan voort

## Besluite
- 2026-12-02 Pretoria FM net weeksdae 13:00-14:00; sender trek self (`362_medium.aac`), ateljee met klank wen (want onbewaak, ateljee-nuus moet kan inbreek).
- 2026-12-03 Vervang bogenoemde: geen skedule op die sender nie. Ateljee (BUTT) stuur na radio.co én direk na sender; BUTT se eie skedule skakel af elke dag 06:00-07:00 en 13:00-14:00, dan speel radio.co Pretoria FM en die sender val terug op radio.co. Sender-volgorde: ateljee > radio.co > rugsteun > noodmusiek (want minder om op die sender te stel).

## Name
- Pretoria FM-stroom = `http://edge.iono.fm/xice/362_medium.aac` (iono.fm stasie 362)
- skedule = die tydgebonde bron (`SCHEDULE_*`-instellings, `active_source=skedule`)
