# Plan: direkte ateljee-skakel (BUTTM → sender)

Doel: die ateljee stuur met BUTTM Professional gelyktydig na radio.co (webluisteraars) en direk oor die ISP se privaat lyn na die sender. Die sender kies self die beste bron:

```
ateljee (harbor, privaat lyn) > hoofstroom (radio.co) > rugsteun-stroom > noodmusiek
```

Die sender is lewendig: alles word eers in die VM gebou en getoets; ontplooiing net met Schalk se go.

## Fase 0 - Inligting en besluite (Schalk)

Bekend: albei persele hang aan die ISP se switches, met vesel verbind (dus waarskynlik laag 2 / VLAN).


- [ ] ISP: laag 2 of 3; gelewer op aparte poort of VLAN-etiket op die bestaande kabel; vaste IP's (gelewer: 18.0.3.5 ateljee, 18.0.3.6 sender); deel dit die vesel met die internet; bandwydte.
- [ ] Ateljee-rekenaar: Windows of macOS (BUTTM het geen Linux nie).
- [ ] radio.co-pakket: watter formaat/bitkoers word toegelaat (AAC?).
- [ ] BUTTM-proefweergawe aflaai (stem elke 5 min op die stroom - nooit op die lug nie).

## Fase 1 - Harbor-inset op die sender (ek, in die VM)

- [x] Konfig-sleutels in `scripts/setup.sh` + `radioctl set`: `STUDIO_HARBOR_PORT` (8010), `STUDIO_HARBOR_PASSWORD` (leeg = af), `STUDIO_HARBOR_ALLOW` (bv. `18.0.3.5 100.64.0.0/10`).
- [ ] `templates/radio-harbor.liq`: `input.harbor` met wagwoord, ingevoeg by 'n merker in `radio.liq` (patroon van `scripts/liquidsoap.sh`) net as `STUDIO_HARBOR=yes`.
- [ ] Voorrang in die fallback: harbor bo die hoofstroom, `track_sensitive=false`, stil-lug-opsporing ook op die harbor (gekoppel maar stil = val terug).
- [ ] `active_source=ateljee` → etikette in `radioctl status`/`--kv`, dashboard-kaartjie, notify-boodskap.
- [x] Firewall: `radio-harbor-firewall.service` laat die poort net toe vanaf `STUDIO_HARBOR_ALLOW` + localhost (enp1s0 dra ook internet, dus op bron-IP, nie koppelvlak nie).
- [ ] VM-toets met ffmpeg as bron: verbind → oorname; ontkoppel → terug na hoofstroom; stilte → terug; verkeerde wagwoord → geweier.

## Fase 2 - BUTTM-proef

- [ ] BUTTM-proefweergawe in die ateljee stuur na die VM (oor NetBird) : bevestig formaat (AAC/MP3 320), herverbinding ná netwerkonderbreking, metadata.
- [ ] Koop Professional (R744,11) wanneer dit werk.

## Fase 3 - Privaat lyn op die sender ✔ (2 Des 2026)

- [x] Gelewer: sender `enp1s0` 18.0.3.6/24, gw 18.0.3.1 (ifupdown); ateljee 18.0.3.5. Die lyn dra ook die internet (verstekroete), so modem bly die enigste rugsteun.
- [x] Watchdog: `enp1s0` is ETH_IFACE en word reeds oorgeslaan - geen verandering nodig.

## Fase 4 - Ontplooiing (Schalk se go)

- [ ] Push, `echo N | sudo radioctl update`, `radioctl set STUDIO_HARBOR_ALLOW "18.0.3.5"` (nie NetBird nie: FLAC oor 4G), `radioctl set STUDIO_HARBOR_PASSWORD <wagwoord>`.
- [ ] BUTTM: tweede bediener (sender, 256-320 kbps); radio.co bly soos dit is.
- [ ] Oorskakeltoets op 'n stil tyd: BUTTM ontkoppel → radio.co neem oor; privaat lyn uit → radio.co.

## Fase 5 - Monitering

- [ ] BUTTM Pro se URL-kennisgewing by ontkoppeling → ntfy-onderwerp.
- [ ] Notify: boodskap as die sender van ateljee na radio.co oorskakel.

## Later

- Buite-uitsendings: via die ateljee (geen verandering op die sender nie), of 'n `/buite`-harbor oor NetBird as dit ooit nodig is.
- Modem-SIM fisies nagaan (rugsteun as die vesel uitval).
