status: oop

# Kennisgewings: ware dooie lug, daaglikse opsomming, gestuurde boodskappe in die log

## Doel
Vandag (2026-12-02 15:35) was daar ±10 s dooie lug toe die hoofstroom vasgehaak het (`clock.radio_input.1: We must catchup 10.11 seconds!`, TLS-uittel), gevolg deur 13 s noodmusiek, en Schalk het niks gehoor nie: `notify.sh` sien net `active_source`-veranderings wat 30 s hou. Hierdie plan laat die sender self meld wanneer daar werklik niks uitgaan nie, en loer kort hikke in 'n daaglikse opsomming. Dien `## Doel`: onbewaak, maar die operateur moet weet wanneer dit nie skoon geloop het nie.

## Lêers
- `templates/radio.liq`: ná `main = normalize(main)`, voor `output.alsa`: stilte- en vashaak-meting op `main`, skryf na gebeurtenislêer `/opt/radio-orania/liquidsoap/events`
- `templates/notify.sh`: lees `events`; dadelike kennisgewing ≥10 s; opsommingslêer `/opt/radio-orania/monitoring/opsomming`; kort bron-uitstappies (<30 s) na opsomming; daaglikse opsomming 08:00; elke stuur/mislukking na stdout (journal)
- `templates/radioctl.sh`: `cmd_logs` aanvaar `notify` (`radioctl logs notify [-f]` → `journalctl -u radio-notify`); help-teks
- `scripts/validation.sh`: geen verandering nodig tensy `events`-lêer se eienaarskap getoets moet word (nie)

## Stappe
1. **Reproduseer die vashaak in `liq-toets`.** Plaaslike Python-bediener wat 'n paar sekondes AAC/MP3 stuur en dan die sok oop hou sonder data (TLS nie nodig nie: `http://`). Kyk of die *hoof*klok (ALSA → in die houer `output.dummy`) ook vashaak of net `clock.radio_input`. — kontrole: log toon `catchup` op watter klok(ke); skryf die bevinding in `## Log` en in `navorsing/liquidsoap-vashaak.md`.
2. **Meting in `radio.liq`.** Op `main` (ná normalize):
   - Stilte: `blank.detect` (of 2.3.2-ekwivalent; bevestig in `liq-toets`) met `threshold=silence_threshold`, `max_blank=2.` → `on_blank` skryf `stilte_begin <epoch>`, `on_noise` skryf `stilte_einde <epoch> <sekondes>`.
   - Vashaak: per-raam-terugroep op `main` (`source.on_frame` of ekwivalent) hou vorige `time()`; gaping >1.0 s → skryf `vashaak <epoch> <sekondes>`.
   - Skryf met `file.write(append=true, …)`, een reël per gebeurtenis. `# ponytail: geen rotasie; gebeure is skaars, voeg rotasie by as die lêer >1 MB word.`
   As stap 1 wys die hoofklok haak nie vas nie (net die invoer), meet die vashaak dan op die bron wat op-lug is via die stilte-meting en laat vashaak-meting weg; noteer in `## Log`. — kontrole: `liq-toets` met die hang-bediener van stap 1 + 'n `sequence([sine(duration=5.), blank(duration=12.), sine()])`-toetsbron: `events` bevat `stilte_begin`/`stilte_einde … 12` en (indien van toepassing) `vashaak … ~10`.
3. **`notify.sh`: gebeure lees.** Hou die lyntal van `events` by (begin: slaan bestaande reëls oor). Reëls:
   - `stilte_begin` sonder `stilte_einde` en ≥10 s oud → `urgent` "Dooie lug: al 10 s stilte op die lug." (een keer per gebeurtenis); die ooreenstemmende `stilte_einde` → `default` "Klank terug ná N s."
   - `stilte_einde` <10 s sonder dat daar 'n kennisgewing was → reël in opsomming.
   - `vashaak` ≥10 s → `urgent` "Klank het N s gehaper (Liquidsoap het vasgehaak)."; <10 s → opsomming.
   - Konstante `DEAD_AIR_SECS=10` bo-aan, langs `STABLE_SECS`.
   — kontrole: `bash -n` + shellcheck; toets-kopie met paaie na 'n tydelike gids, `curl`-stub op `PATH` wat sy argumente na 'n lêer skryf; voer reëls in `events` in; stub-uitset bevat die verwagte titels/boodskappe en niks vir die <10 s-geval nie.
4. **`notify.sh`: kort bron-uitstappies.** In `check` vir `source`: keer die kandidaat terug na `reported` voor `STABLE_SECS` verby is, en was die kandidaat `Rugsteun-stroom` of `Noodmusiek` → opsomming "HH:MM kort na <bron> (N s)". — kontrole: toets-kopie met vals `active_source`: Hoofstroom → Noodmusiek 13 s → Hoofstroom gee 'n opsommingsreël, geen kennisgewing.
5. **`notify.sh`: daaglikse opsomming + log.** Opsommingsreëls word bygevoeg aan `/opt/radio-orania/monitoring/opsomming` (oorleef herbegin). Elke lus: is dit ≥08:00 en nog nie vandag gestuur nie (datum in `/opt/radio-orania/monitoring/opsomming.gestuur`) en is die lêer nie leeg nie → `low` "Kort onderbrekings (24 uur): N" + reëls, dan lêer leeg maak. `send_now` druk `gestuur: <prioriteit> <boodskap>` of `MISLUK: <boodskap>` na stdout. — kontrole: toets-kopie met `date`-stub op 08:00 en 'n gevulde opsomming: een stuur, lêer leeg, `.gestuur` = vandag; tweede lus stuur niks.
6. **`radioctl logs notify`.** `cmd_logs`: `notify` → `journalctl -u radio-notify -n 100`, `notify -f` → `-f`; bestaande `-f` bly werk. — kontrole: `bash -n` + shellcheck; met `journalctl`-stub op `PATH` gee `radioctl logs notify` die regte argumente.

## Aanvaarding
- `liq-toets`: 12 s stilte → `events` bevat `stilte_begin` en `stilte_einde … 12`; geen reëls tydens gewone klank.
- notify-toets: ≥10 s dooie lug → presies een `urgent`-kennisgewing + een "terug"-kennisgewing; 5 s → geen kennisgewing, een opsommingsreël.
- notify-toets: 13 s noodmusiek → opsommingsreël, geen kennisgewing; 08:00 → een opsomming, daarna leeg.
- Elke `send_now` laat 'n `gestuur:`/`MISLUK:`-reël in die journal.
- `bash -n` + `shellcheck -x` skoon op `templates/notify.sh`, `templates/radioctl.sh`.

## Prestasie-begroting
Geen nuwe prosesse, dienste of tydhouers nie. Liquidsoap: een per-raam-terugroep (net `time()`-vergelyking) en een `blank.detect`. `notify.sh` bly by sy 5 s-lus; lees net nuwe reëls van `events`.

## Buite bestek
- Korter wagtyd voor oorskakeling op 'n vashakende stroom (Schalk: nie nou nie).
- Drempels instelbaar via `radioctl set` (konstantes in `notify.sh`; voeg by as Schalk dit wil verstel).
- Beheerpaneel-aanduiding van laaste onderbreking.
- Ontplooiing op die sender: net ná Schalk se ja.

## Ingryp

## Vrae

## Log
- 2026-12-02: besluite Schalk: dadelike kennisgewing by ≥10 s dooie lug; opsomming daagliks 08:00 oor 24 uur, net as daar iets was.

## Verslag
