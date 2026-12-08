status: vervang (sien CONTEXT.md besluit 2026-12-03)

# Skedule-bron: Pretoria FM weeksdae 13:00-14:00

## Doel
Die sender saai Ma-Vr 13:00-14:00 self Pretoria FM uit, sonder dat die ateljee iets doen. Buite die venster is daar geen koppeling nie. Dien `## Doel`: onbewaak, self oorskakel en herstel.

Voorrang binne die venster: ateljee (net as daar klank is) > Pretoria FM > Radio.co (primer) > rugsteun-stroom (as gestel) > noodmusiek. Buite die venster bly die huidige volgorde.

## Lêers
- `templates/radio-schedule-stream.liq` (nuut): bron + koppel-draad
- `templates/radio-switch-schedule-branch.liq` (nuut): een `switch_sources`-inskrywing
- `templates/radio.liq`: merkers `# __SCHEDULE_STREAM_INSERT_POINT__` (ná `# __BACKUP_RADIO_INSERT_POINT__`) en `# __SCHEDULE_SWITCH_BRANCH__` (direk ná `# __STUDIO_SWITCH_BRANCH__`)
- `scripts/liquidsoap.sh`: voeg in as `SCHEDULE_STREAM_URL` nie leeg is nie; vervang URL/predikate; vee merkers uit
- `templates/radioctl.sh`: `SETTABLE_KEYS` + validasie + toepas-groep (liquidsoap.sh + herbegin), `status`-etiket `skedule`
- `templates/notify.sh`: `read_source` etiket `skedule) echo "Skedule (Pretoria FM)"`
- `dash/main.go`: `sources` (r. ~728), INSTELLINGS-items, `desc`; `dash/bin/*` herbou
- `README.md`: bronvolgorde-afdeling

## Stappe
1. Liquidsoap-templates + merkers. Instellings: `SCHEDULE_STREAM_URL` (verstek leeg = af), `SCHEDULE_WINDOW` (verstek `13:00-14:00`), `SCHEDULE_DAYS` (verstek `1-5`, Ma=1). liquidsoap.sh bou twee predikate: speel = `{(1w-5w) and 13h00m-14h00m}`, koppel = een minuut vroeër (`12h59m`). Koppel-draad elke 5 s: binne koppel-venster en nie `is_started()` → `start()`; daarbuite en gestart → `stop()`. `input.http(start=false, id="schedule_input", …)` met `blank.strip` + `buffer.adaptative` soos `radio-backup-stream.liq`. Switch-inskrywing: `("skedule", {auto() and schedule_play() and schedule_connected()}, schedule_radio)`. — kontrole: in `liq-toets` (`settings.init.allow_root := true` net in die toets): venster = nou+1 tot nou+3 min met URL `http://edge.iono.fm/xice/362_medium.aac`; log wys koppel ~1 min voor, `active_source` = `skedule` binne die venster, terug na `primer` en ontkoppel ná die einde. Weekdag-sintaksis (`1w`) eers met `liquidsoap -i`/proef bevestig.
2. radioctl: sleutels + validasie (`SCHEDULE_STREAM_URL` leeg of `is_valid_url`; `SCHEDULE_WINDOW` `^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$`; `SCHEDULE_DAYS` `^[1-7](-[1-7])?$`), toepas via liquidsoap.sh + herbegin, `status`-etiket. — kontrole: `bash -n` + shellcheck; met stub-`environment.conf` weier `set SCHEDULE_WINDOW 25:00-14:00`, aanvaar `13:00-14:00`.
3. notify.sh + dash: etiket "Skedule (Pretoria FM)"; INSTELLINGS "Skedule-URL", "Skedule-tyd" (needs SCHEDULE_STREAM_URL), "Skedule-dae" (needs SCHEDULE_STREAM_URL); `desc`-teks. `dash/build.sh` via golang:1.24-houer. — kontrole: `go run . -f voorbeeld.kv` met `source=skedule` wys die etiket; tmux-skermskoot.
4. README: bronvolgorde normaal/probleem (WhatsApp-teks as basis). — kontrole: lees deur.

## Aanvaarding
- `liq-toets`: `active_source` = `skedule` binne die venster, `primer` daarbuite; geen `schedule_input`-koppeling buite koppel-venster in die log.
- Ateljee met klank binne die venster → `ateljee`; stil ateljee → `skedule`.
- Pretoria FM-URL ongeldig/af binne die venster → `primer`, geen stilte op lug.
- `SCHEDULE_STREAM_URL` leeg → gegenereerde radio.liq is identies aan vandag s'n (geen skedule-kode).
- `bash -n` + shellcheck skoon op elke veranderde skrip; dash bou vir amd64/arm64.

## Prestasie-begroting
Een ekstra `thread.run.recurrent` (5 s), net as skedule aan is. Geen netwerkverkeer buite die venster (~0,9 GB/maand teen 80 kbps, 1 uur x weeksdae ~0,6 GB). Geen nuwe stelseldienste.

## Buite bestek
- Meer as een venster of verskillende tye per dag (eers by tweede werklike geval).
- Setup-wizard-vraag (instel via `radioctl set` / dash).
- Ontplooiing op die lewendige sender: net met Schalk se uitdruklike go, apart.

## Ingryp

## Vrae
- Bevestig: ateljee-PC bereik die sender oor die privaat lyn ook as die internet af is (vir die WhatsApp-teks).

## Log

## Verslag
