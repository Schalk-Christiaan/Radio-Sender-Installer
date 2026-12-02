// Wegwerp-prototipe: Radio Orania beheerpaneel in Go + Bubble Tea.
//
// Status kom uit `radioctl status --kv` (of -f <lêer>); elke aksie loop
// `sudo radioctl ...`. Met -f loop niks werklik nie (proefmodus): die
// paneel sê wat dit sou gedoen het.
package main

import (
	"bufio"
	"flag"
	"fmt"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"time"

	"github.com/charmbracelet/bubbles/textinput"
	tea "github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/lipgloss"
	"github.com/charmbracelet/x/ansi"
)

var kvFile = flag.String("f", "", "lees status uit hierdie .kv-lêer (proefmodus: geen radioctl nie)")

// Kleurrolle. Die konsole (tty1) het net 8/16 kleure; lipgloss skaal dit af.
var (
	cAccent = lipgloss.Color("#E8A33D") // seleksie en aksie
	cShadow = lipgloss.Color("238")     // logo-skaduwee
	cOK     = lipgloss.Color("#5FD787")
	cWarn   = lipgloss.Color("#FFD75F")
	cBad    = lipgloss.Color("#FF5F5F")
	cDim    = lipgloss.Color("#8A8A8A") // sekondêre teks, net op die grond
	cOnFill = lipgloss.Color("#000000") // teks op 'n gekleurde vlak
)

// Glyph-stel: die fisiese konsole (TERM=linux) se lettertipe het net die
// ou CP437-stel (█ ░ ─ │ ┌), nie ▂▃▅ › ✓ … nie.
var console = os.Getenv("TERM") == "linux"

func g(fancy, plain string) string {
	if console {
		return plain
	}
	return fancy
}

// Logo-font: 8 pixelrye per letter, as halfblokke (▀ ▄ █) in 4 teksrye.
// Halfblokke is in die ou CP437-stel en werk dus ook op tty1, en 'n
// pixel is ongeveer vierkantig, so rondings lyk rond. Net die letters wat
// die stasienaam nodig het; 'n ander naam val terug op vet teks.
var logoBits = map[rune][8]string{
	'R': {"#####.", "######", "##..##", "##..##", "#####.", "####..", "##.##.", "##..##"},
	'A': {".####.", "######", "##..##", "##..##", "######", "######", "##..##", "##..##"},
	'D': {"#####.", "######", "##..##", "##..##", "##..##", "##..##", "######", "#####."},
	'I': {"##", "##", "##", "##", "##", "##", "##", "##"},
	'O': {".####.", "######", "##..##", "##..##", "##..##", "##..##", "######", ".####."},
	'N': {"##..##", "###.##", "######", "######", "##.###", "##..##", "##..##", "##..##"},
	' ': {"..", "..", "..", "..", "..", "..", "..", ".."},
}

// Pixel-soorte op die logo-doek.
const (
	pxLeeg byte = iota
	pxInk
	pxAksent
	pxSkaduwee
)

// fitLogo: die grootste logo wat in w kolomme en rows teksrye pas, of nil.
// 'n Groter-as-basis logo moet nog spare rye vir ander inhoud oorlaat.
func fitLogo(name string, w, rows, spare int) []string {
	for k := 3; k >= 1; k-- {
		need := rows
		if k > 1 {
			need -= spare
		}
		if l := logo(name, k); l != nil && lipgloss.Width(l[0]) <= w && len(l) <= need {
			return l
		}
	}
	return nil
}

// logo bou die naam in groot letters, elke font-pixel k×k doek-pixels, met
// 'n skaduwee k pixels regs en onder; eerste woord in ink, die res in die
// aksent (Orania-oranje). Nil as 'n letter ontbreek.
func logo(name string, k int) []string {
	// Doek: 8k letterrye + k skaduwee-rye, afgerond na ewe (2 pixels per teksry).
	n := 9 * k
	n += n % 2
	cv := make([][]byte, n)
	word := 0
	for _, ch := range strings.ToUpper(name) {
		bits, ok := logoBits[ch]
		if !ok {
			return nil
		}
		if ch == ' ' {
			word++
		}
		kind := pxInk
		if word > 0 {
			kind = pxAksent
		}
		for r := range cv {
			line := strings.Repeat(".", len(bits[0])) + "."
			if r < 8*k {
				line = bits[r/k] + "."
			}
			for _, c := range line {
				px := pxLeeg
				if c == '#' {
					px = kind
				}
				for range k {
					cv[r] = append(cv[r], px)
				}
			}
		}
	}
	for r := len(cv) - 1; r >= k; r-- {
		for c := len(cv[r]) - 1; c >= k; c-- {
			if cv[r][c] == pxLeeg && (cv[r-k][c-k] == pxInk || cv[r-k][c-k] == pxAksent) {
				cv[r][c] = pxSkaduwee
			}
		}
	}
	color := map[byte]lipgloss.TerminalColor{pxInk: lipgloss.NoColor{}, pxAksent: cAccent, pxSkaduwee: cShadow}
	rows := make([]string, len(cv)/2)
	for r := range rows {
		top, bot := cv[2*r], cv[2*r+1]
		for c := range top {
			t, b := top[c], bot[c]
			st := lipgloss.NewStyle().Bold(true)
			switch {
			case t == pxLeeg && b == pxLeeg:
				rows[r] += " "
			case t == b:
				rows[r] += st.Foreground(color[t]).Render("█")
			case b == pxLeeg:
				rows[r] += st.Foreground(color[t]).Render("▀")
			case t == pxLeeg:
				rows[r] += st.Foreground(color[b]).Render("▄")
			case b == pxSkaduwee: // letter bo, skaduwee onder
				rows[r] += st.Foreground(color[t]).Background(cShadow).Render("▀")
			default: // skaduwee bo, letter onder
				rows[r] += st.Foreground(color[b]).Background(cShadow).Render("▄")
			}
		}
	}
	return rows
}

func fg(c lipgloss.Color) lipgloss.Style { return lipgloss.NewStyle().Foreground(c) }

var bold = lipgloss.NewStyle().Bold(true)

// ---- Aksies ---------------------------------------------------------

type choice struct{ label, arg string }

type toggle struct {
	status       []string // radioctl-args wat die huidige toestand gee
	offWord      string   // statusantwoord wat "afgeskakel/geblokkeer" beteken
	on, off      []string // args om terug te stel / af te skakel
	onLb, offLbl string   // etiket vir elke toestand
}

type item struct {
	label    string
	args     []string // radioctl-args; 'n gevraagde waarde word agteraan gesit
	ask      string   // vra 'n waarde (etiket bo die veld)
	hint     []string // radioctl-args waarvan die uitset bo die veld staan
	exact    string   // die getikte waarde moet presies dit wees (gevaarlik)
	confirm  string   // bevestiging wat die gevolg noem
	choices  []choice
	handover bool   // gee die terminaal oor (interaktief of lang uitset)
	shell    string // handover deur sh -c (bv. pyp na less)
	tog      *toggle
	needs    string // "SLEUTEL" (nie leeg nie) of "SLEUTEL=waarde"; anders versteek
}

type tab struct {
	name   string
	danger bool
	items  []item
}

var tabs = []tab{
	{name: "BEHEER", items: []item{
		{label: "Begin radio", args: []string{"start"}},
		{label: "Stop radio", args: []string{"stop"}, confirm: "Stop die radio? Die sender gaan stil op lug tot jy weer begin."},
		{label: "Herbegin radio", args: []string{"restart"}, confirm: "Herbegin die radio? Ongeveer 10 s stilte op lug."},
		{label: "Wissel bron", args: []string{"wissel"}, choices: []choice{
			{"Outomaties: ateljee eerste (aanbeveel)", "outomaties"}, {"Bron 1: hoofstroom", "1"},
			{"Bron 2: rugsteun-stroom", "2"}, {"Noodmusiek", "musiek"}}},
		{label: "Volume", args: []string{"set", "VOLUME"}, ask: "Volume, 0 tot 100"},
	}},
	{name: "INLIGTING", items: []item{
		{label: "Stelsel-syfers", args: []string{"sysstats"}},
		{label: "Buffer", args: []string{"bufferstat"}},
		{label: "Data-gebruik", args: []string{"datausage"}},
		{label: "Modem", args: []string{"modem"}},
		{label: "Media", args: []string{"media"}},
		{label: "Logs", args: []string{"logs"}, handover: true, shell: "sudo radioctl logs | less -R"},
	}},
	{name: "INSTELLINGS", items: []item{
		{label: "Stroom-URL", args: []string{"set", "STREAM_URL"}, ask: "Nuwe stroom-URL"},
		{label: "Rugsteun-URL", args: []string{"set", "BACKUP_STREAM_URL"}, ask: "Rugsteun-stroom-URL (leeg skakel dit af)"},
		{label: "Stilte-drempel", args: []string{"set", "SILENCE_THRESHOLD"}, ask: "Sekondes stilte voor oorskakel"},
		{label: "Stroom-buffer", args: []string{"set", "STREAM_BUFFER_MAX"}, ask: "Maksimum stroom-buffer in sekondes"},
		{label: "Stasienaam", args: []string{"set", "STATION_NAME"}, ask: "Nuwe stasienaam"},
		{label: "Klankkaart", args: []string{"set", "ALSA_DEVICE"}, ask: "ALSA-toestel, bv. hw:0,0"},
		{label: "Klank-uitgang", args: []string{"set", "AUDIO_PORT"}, ask: "Aux-poort (naam uit die lys hierbo)", hint: []string{"audio-ports"}},
		{label: "Musiek-gewig", args: []string{"set", "MUSIC_WEIGHT"}, ask: "Musiek-gewig (heelgetal)"},
		{label: "Sweeper-gewig", args: []string{"set", "SWEEPER_WEIGHT"}, ask: "Sweeper-gewig (heelgetal)"},
		{label: "Primêre netwerk", args: []string{"set", "PRIMARY_NETWORK"}, needs: "INSTALL_MODEM_FAILOVER=yes", choices: []choice{{"Privaat lyn (ethernet)", "ethernet"}, {"4G-modem", "modem"}}},
		{label: "Netwerk-oorskakel", args: []string{"set", "NETWORK_FAILOVER_DELAY"}, needs: "INSTALL_MODEM_FAILOVER=yes", ask: "Sekondes voor oorskakel na die modem"},
		{label: "ntfy-URL", args: []string{"set", "NTFY_URL"}, ask: "ntfy topic-URL (leeg skakel dit af)"},
		{label: "ntfy-token", args: []string{"set", "NTFY_TOKEN"}, needs: "NTFY_URL", ask: "ntfy toegangs-token (leeg vir geen)"},
		{label: "Modem-herinnering", args: []string{"set", "NOTIFY_MODEM_REMINDER"}, needs: "NTFY_URL", ask: "Elke hoeveel minute (0 = af)"},
		{label: "Ateljee-IP's", args: []string{"set", "STUDIO_HARBOR_ALLOW"}, ask: "IPv4-adresse, spasie-geskei, bv. 18.0.3.5"},
		{label: "Ateljee-wagwoord", args: []string{"set", "STUDIO_HARBOR_PASSWORD"}, needs: "STUDIO_HARBOR_ALLOW", ask: "Minstens 8 letters/syfers (leeg skakel die ateljee af)"},
		{label: "Ateljee-poort", args: []string{"set", "STUDIO_HARBOR_PORT"}, needs: "STUDIO_HARBOR_PASSWORD", ask: "Poort 1024 tot 65535"},
	}},
	{name: "ONDERHOUD", items: []item{
		{label: "Maak rugsteun", args: []string{"backup"}},
		{label: "Opdateer sagteware", args: []string{"update"}, handover: true, confirm: "Opdateer nou? Die radio herbegin dalk (kort stilte)."},
		{label: "Herkonfigureer", args: []string{"reconfigure"}, handover: true, confirm: "Herkonfigureer? Die opstelling-vrae loop weer van voor af."},
	}},
	{name: "GEVAARLIK", danger: true, items: []item{
		{label: "Wys wagwoorde", args: []string{"passwords"}, handover: true, shell: "sudo radioctl passwords; printf '\\nDruk Enter om terug te gaan '; read _"},
		{label: "Verwyder alles", args: []string{"uninstall"}, handover: true, ask: "Tik VERWYDER om alles permanent te verwyder", exact: "VERWYDER"},
	}},
	{name: "TOETS", items: []item{
		{label: "Bron 1", tog: &toggle{[]string{"test-source-status", "1"}, "gestop", []string{"test-source-start", "1"}, []string{"test-source-stop", "1"}, "loop", "gestop"}},
		{label: "Bron 2", tog: &toggle{[]string{"test-source-status", "2"}, "gestop", []string{"test-source-start", "2"}, []string{"test-source-stop", "2"}, "loop", "gestop"}},
		{label: "Internet", tog: &toggle{[]string{"test-internet-status"}, "geblokkeer", []string{"test-internet-restore"}, []string{"test-internet-block"}, "normaal", "geblokkeer (60 s)"}},
		{label: "Diens-ineenstorting", args: []string{"test-service-crash"}, confirm: "Maak die radio-diens dood? Werklike stilte op lug tot systemd dit herbegin."},
		{label: "Kennisgewing", args: []string{"test-notify"}},
		{label: "Klankkaart", args: []string{"test-soundcard"}},
	}},
}

// Hoofskerm-sneltoetse: die aksies wat die operateur in 'n krisis nodig het.
var hot = []struct {
	key, label string
	tab, item  int
}{
	{"b", "Begin", 0, 0}, {"s", "Stop", 0, 1}, {"h", "Herbegin", 0, 2}, {"w", "Wissel bron", 0, 3}, {"l", "Logs", 1, 5},
}

// ---- Model ----------------------------------------------------------

type mode int

const (
	normal mode = iota
	asking
	confirming
	choosing
	busy
)

type (
	kv      map[string]string
	tick    time.Time
	doneMsg struct {
		label, out string
		err        error
		keepAsk    bool // fout op 'n gevraagde waarde: hou die veld oop
	}
	hintMsg string
	togMsg  struct {
		idx   int
		state string
	}
)

type model struct {
	s       kv
	w, h    int
	tab     int
	sel     int
	num     string // getikte opsienommer
	mode    mode
	in      textinput.Model
	hint    string
	csel    int
	busyLbl string
	busyAt  time.Time
	msg     string
	msgOK   bool
	out     string // meerreël-uitset van INLIGTING-aksies
	togs    map[int]string
	dry     bool
	dryTogs map[int]bool
	read    time.Time
	menu    bool // false = hoofskerm (op lug), true = volle kieslys
	cfg     kv   // huidige instellings, net vir die kieslys
}

func readStatus() kv {
	var b []byte
	var err error
	if *kvFile != "" {
		b, err = os.ReadFile(*kvFile)
	} else {
		b, err = exec.Command("sudo", "-n", "radioctl", "status", "--kv").Output()
	}
	s := kv{}
	if err != nil {
		s["fout"] = err.Error()
		return s
	}
	sc := bufio.NewScanner(strings.NewReader(string(b)))
	for sc.Scan() {
		if k, v, ok := strings.Cut(sc.Text(), "="); ok {
			switch k {
			case "down":
				v = strings.TrimSpace(s[k] + " " + v)
			case "event": // nuutste eerste, een per reël
				v = strings.TrimSpace(s[k] + "\n" + v)
			}
			s[k] = v
		}
	}
	return s
}

// readConfig gee die huidige instellings vir die kieslys. Geheime sleutels
// word nooit gewys nie (sien current).
func readConfig(dry bool) kv {
	var b []byte
	var err error
	if dry {
		b, err = os.ReadFile("voorbeeld.conf")
	} else {
		b, err = exec.Command("sudo", "-n", "radioctl", "get").Output()
	}
	c := kv{}
	if err != nil {
		return c
	}
	for _, l := range strings.Split(string(b), "\n") {
		if k, v, ok := strings.Cut(l, "="); ok && !strings.HasPrefix(strings.TrimSpace(k), "#") {
			c[strings.TrimSpace(k)] = strings.Trim(strings.TrimSpace(v), `"'`)
		}
	}
	return c
}

// current: die huidige waarde van 'n instellings-item, of "".
// desc: wat elke instelling doen, gewys onder die lys en bo die invoerveld.
var desc = map[string]string{
	"VOLUME":                 "Hoe hard die klank na die FM-sender gaan. 100 is vol; laat dit daar tensy die sender oorstuur.",
	"AUDIO_PORT":             "Watter aux-uitgang op die klankkaart die sender voed. Leeg = die kaart se verstek-uitgang.",
	"STREAM_URL":             "Die hoofstroom (bron 1) wat normaalweg op lug gaan.",
	"BACKUP_STREAM_URL":      "Tweede stroom (bron 2) as die hoofstroom wegval of stil raak. Leeg = geen rugsteun-stroom.",
	"STATION_NAME":           "Die naam bo-aan hierdie skerm en in die stelseldiens.",
	"MUSIC_WEIGHT":           "Noodmusiek: hoeveel liedjies speel vir elke sweeper-blok. Saam met Sweeper-gewig, bv. 4 en 1.",
	"SWEEPER_WEIGHT":         "Noodmusiek: hoe gereeld 'n sweeper (stasie-ID) tussen die liedjies speel.",
	"ALSA_DEVICE":            "Die klankkaart wat aan die FM-sender gekoppel is, bv. hw:0,0. Verkeerd = stilte op lug.",
	"SILENCE_THRESHOLD":      "Hoeveel sekondes stilte op 'n stroom voor die radio na die volgende bron oorskakel.",
	"STREAM_BUFFER_MAX":      "Sekondes stroom wat gebuffer word. Meer oorleef langer internet-hikke, maar loop verder agter.",
	"PRIMARY_NETWORK":        "Watter internetverbinding eerste gebruik word. Die ander is die rugsteun.",
	"NETWORK_FAILOVER_DELAY": "Hoeveel sekondes die primêre netwerk af moet wees voor die sender na die 4G-modem oorskakel.",
	"NTFY_URL":               "ntfy-onderwerp waarheen foon-kennisgewings gaan (stilte, bronwissel). Leeg = af.",
	"NTFY_TOKEN":             "Toegangs-token as die ntfy-bediener een vra. Leeg as die onderwerp oop is.",
	"STUDIO_HARBOR_PASSWORD": "Wagwoord wat BUTTM in die ateljee gebruik om direk na die sender te stuur. Leeg = ateljee af.",
	"STUDIO_HARBOR_ALLOW":    "Net hierdie adresse mag na die ateljee-ingang stuur, bv. 18.0.3.5 oor die privaat lyn.",
	"STUDIO_HARBOR_PORT":     "Poort waarop die sender na BUTTM luister (verstek 8010). Moet dieselfde wees as in BUTTM.",
	"NOTIFY_MODEM_REMINDER":  "Herinner elke soveel minute terwyl die sender op die 4G-modem loop (data kos geld). 0 = af.",
}

func (m model) current(it item) string {
	if len(it.args) < 2 || it.args[0] != "set" {
		return ""
	}
	key := it.args[1]
	v, ok := m.cfg[key]
	switch {
	case !ok:
		return ""
	case strings.Contains(key, "TOKEN") || strings.Contains(key, "PASSWORD"):
		if v != "" {
			return "(gestel)"
		}
		return "(leeg)"
	case v == "" && key == "AUDIO_PORT":
		return "verstek"
	case v == "":
		return "(leeg)"
	case key == "VOLUME":
		return v + " %"
	}
	for _, c := range it.choices {
		if c.arg == v {
			return c.label
		}
	}
	return v
}

func (m *model) cur() item { return m.items()[m.sel] }

// items: die oortjie se items sonder dié wat nou niks sou doen nie (needs).
// Sonder gelese konfigurasie word alles gewys.
func (m model) items() []item {
	var out []item
	for _, it := range tabs[m.tab].items {
		k, want, eq := strings.Cut(it.needs, "=")
		v := m.cfg[k]
		if it.needs == "" || len(m.cfg) == 0 || (eq && v == want) || (!eq && v != "") {
			out = append(out, it)
		}
	}
	return out
}

func every() tea.Cmd {
	return tea.Tick(time.Second, func(t time.Time) tea.Msg { return tick(t) })
}

func (m model) Init() tea.Cmd { return every() }

// radioctl loop 'n opdrag en vang die uitset; in proefmodus net 'n beskrywing.
func (m model) radioctl(label string, keepAsk bool, args ...string) tea.Cmd {
	dry := m.dry
	return func() tea.Msg {
		if dry {
			time.Sleep(700 * time.Millisecond)
			return doneMsg{label: label, out: "Proefmodus: sou `sudo radioctl " + strings.Join(args, " ") + "` loop."}
		}
		out, err := exec.Command("sudo", append([]string{"radioctl"}, args...)...).CombinedOutput()
		return doneMsg{label, strings.TrimSpace(string(out)), err, keepAsk}
	}
}

func (m model) handover(it item, extra ...string) tea.Cmd {
	args := append(append([]string{}, it.args...), extra...)
	if m.dry {
		return func() tea.Msg {
			return doneMsg{label: it.label, out: "Proefmodus: sou die skerm oorgee aan `sudo radioctl " + strings.Join(args, " ") + "`."}
		}
	}
	c := exec.Command("sudo", append([]string{"radioctl"}, args...)...)
	if it.shell != "" {
		c = exec.Command("sh", "-c", it.shell)
	}
	return tea.ExecProcess(c, func(err error) tea.Msg { return doneMsg{label: it.label, err: err} })
}

func (m model) queryToggles() tea.Cmd {
	var cmds []tea.Cmd
	for i, it := range m.items() {
		if it.tog == nil {
			continue
		}
		i, it, dry, on := i, it, m.dry, m.dryTogs[i]
		cmds = append(cmds, func() tea.Msg {
			if dry {
				if on {
					return togMsg{i, it.tog.offWord}
				}
				return togMsg{i, ""}
			}
			out, _ := exec.Command("sudo", append([]string{"radioctl"}, it.tog.status...)...).Output()
			return togMsg{i, strings.TrimSpace(string(out))}
		})
	}
	return tea.Batch(cmds...)
}

// activate voer die gekose item uit, of begin sy vraag/bevestiging/keuse.
func (m model) activate() (tea.Model, tea.Cmd) {
	it := m.cur()
	m.msg, m.out = "", ""
	switch {
	case it.confirm != "":
		m.mode = confirming
		return m, nil
	case len(it.choices) > 0:
		m.mode, m.csel = choosing, 0
		return m, nil
	case it.ask != "":
		return m.startAsk(it)
	case it.tog != nil:
		args := it.tog.off
		if m.togs[m.sel] == it.tog.offWord {
			args = it.tog.on
		}
		if m.dry {
			m.dryTogs[m.sel] = !m.dryTogs[m.sel]
		}
		return m.run(it.label, false, args...)
	case it.handover:
		return m, m.handover(it)
	}
	return m.run(it.label, false, it.args...)
}

func (m model) startAsk(it item) (tea.Model, tea.Cmd) {
	m.mode, m.hint = asking, ""
	m.in = textinput.New()
	m.in.Prompt = g("› ", "> ")
	m.in.CharLimit = 200
	m.in.Width = 50
	m.in.Focus()
	if len(it.hint) > 0 {
		if m.dry {
			m.hint = "(proefmodus: hier kom `radioctl " + strings.Join(it.hint, " ") + "` se lys)"
		} else {
			hint := it.hint
			return m, tea.Batch(textinput.Blink, func() tea.Msg {
				out, _ := exec.Command("sudo", append([]string{"radioctl"}, hint...)...).CombinedOutput()
				return hintMsg(strings.TrimSpace(string(out)))
			})
		}
	}
	return m, textinput.Blink
}

func (m model) run(label string, keepAsk bool, args ...string) (tea.Model, tea.Cmd) {
	if !keepAsk {
		m.mode = busy
	}
	m.busyLbl, m.busyAt = label, time.Now()
	return m, m.radioctl(label, keepAsk, args...)
}

func (m model) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case tea.WindowSizeMsg:
		m.w, m.h = msg.Width, msg.Height
		return m, nil
	case tick:
		if time.Since(m.read) >= 2*time.Second {
			m.s, m.read = readStatus(), time.Now()
		}
		return m, every()
	case hintMsg:
		m.hint = string(msg)
		return m, nil
	case togMsg:
		m.togs[msg.idx] = msg.state
		return m, nil
	case doneMsg:
		m.busyLbl = ""
		m.msgOK = msg.err == nil
		m.msg = msg.label + ": " + lastLines(msg.out, 1)
		if msg.out == "" {
			m.msg = msg.label + ": klaar"
		}
		if msg.err != nil {
			m.msg = msg.label + " het misluk: " + firstNonEmpty(lastLines(msg.out, 2), msg.err.Error())
		}
		if msg.keepAsk && msg.err != nil {
			m.mode = asking // waarde bly in die veld om reg te stel
			return m, nil
		}
		if tabs[m.tab].name == "INLIGTING" && strings.Contains(msg.out, "\n") {
			m.out = msg.out
			m.msg = ""
		}
		m.mode = normal
		m.read = time.Time{} // lees status dadelik weer
		if m.menu {
			m.cfg = readConfig(m.dry)
			m.sel = min(m.sel, len(m.items())-1) // 'n instelling kan pas verdwyn het
		}
		return m, m.queryToggles()
	case tea.KeyMsg:
		return m.key(msg)
	}
	if m.mode == asking {
		var c tea.Cmd
		m.in, c = m.in.Update(msg)
		return m, c
	}
	return m, nil
}

func (m model) key(k tea.KeyMsg) (tea.Model, tea.Cmd) {
	if k.String() == "ctrl+c" {
		return m, tea.Quit
	}
	it := m.cur()
	switch m.mode {
	case busy:
		return m, nil
	case asking:
		if m.busyLbl != "" { // stoor loop nog
			return m, nil
		}
		switch k.String() {
		case "esc":
			m.mode, m.msg = normal, ""
			return m, nil
		case "enter":
			v := strings.TrimSpace(m.in.Value())
			if it.exact != "" {
				if v != it.exact {
					m.msg, m.msgOK = "Nie verwyder nie: tik presies "+it.exact+".", false
					return m, nil
				}
				m.mode = normal
				return m, m.handover(it)
			}
			m.msg = ""
			return m.run(it.label, true, append(append([]string{}, it.args...), v)...)
		}
		var c tea.Cmd
		m.in, c = m.in.Update(k)
		return m, c
	case confirming:
		switch strings.ToLower(k.String()) {
		case "j", "y":
			m.mode = normal
			if it.handover {
				return m, m.handover(it)
			}
			return m.run(it.label, false, it.args...)
		case "n", "esc":
			m.mode, m.msg = normal, ""
		}
		return m, nil
	case choosing:
		switch k.String() {
		case "up":
			m.csel = (m.csel + len(it.choices) - 1) % len(it.choices)
		case "down":
			m.csel = (m.csel + 1) % len(it.choices)
		case "esc":
			m.mode = normal
		case "enter":
			ch := it.choices[m.csel]
			return m.run(it.label+" → "+ch.label, false, append(append([]string{}, it.args...), ch.arg)...)
		default:
			if n, err := strconv.Atoi(k.String()); err == nil && n >= 1 && n <= len(it.choices) {
				m.csel = n - 1
			}
		}
		return m, nil
	}

	// normal, hoofskerm
	if !m.menu {
		key := strings.ToLower(k.String())
		switch key {
		case "q":
			return m, tea.Quit
		case "m", "enter":
			m.menu, m.msg, m.out, m.sel, m.num = true, "", "", 0, ""
			m.cfg = readConfig(m.dry)
			m.sel = min(m.sel, len(m.items())-1) // 'n instelling kan pas verdwyn het
			m.togs = map[int]string{}
			return m, m.queryToggles()
		}
		for _, h := range hot {
			if key == h.key {
				m.tab, m.sel = h.tab, h.item
				return m.activate()
			}
		}
		return m, nil
	}

	// normal, kieslys
	items := m.items()
	switch k.String() {
	case "q", "Q":
		return m, tea.Quit
	case "esc":
		m.menu, m.msg, m.out = false, "", ""
		return m, nil
	case "left", "right":
		d := 1
		if k.String() == "left" {
			d = len(tabs) - 1
		}
		m.tab, m.sel, m.num, m.msg, m.out = (m.tab+d)%len(tabs), 0, "", "", ""
		m.togs = map[int]string{}
		return m, m.queryToggles()
	case "up":
		m.sel, m.num = (m.sel+len(items)-1)%len(items), ""
	case "down":
		m.sel, m.num = (m.sel+1)%len(items), ""
	case "enter":
		m.num = ""
		return m.activate()
	case "backspace":
		if m.num != "" {
			m.num = m.num[:len(m.num)-1]
		}
	default:
		if _, err := strconv.Atoi(k.String()); err == nil {
			n, _ := strconv.Atoi(m.num + k.String())
			if n >= 1 && n <= len(items) {
				m.num, m.sel = m.num+k.String(), n-1
			} else if d, _ := strconv.Atoi(k.String()); d >= 1 && d <= len(items) {
				m.num, m.sel = k.String(), d-1
			}
		}
	}
	return m, nil
}

func lastLines(s string, n int) string {
	l := strings.Split(strings.TrimSpace(s), "\n")
	if len(l) > n {
		l = l[len(l)-n:]
	}
	return strings.Join(l, " / ")
}

func firstNonEmpty(a, b string) string {
	if a != "" {
		return a
	}
	return b
}

// ---- Weergawe -------------------------------------------------------

var sources = []struct{ id, name string }{
	{"ateljee", "Ateljee"}, {"primer", "Hoofstroom"}, {"rugsteun", "Rugsteun-stroom"}, {"noodmusiek", "Noodmusiek"},
}

func (m model) get(k string) string { return m.s[k] }

func state(v string) string {
	switch v {
	case "ja":
		return fg(cOK).Render("werk")
	case "nee":
		return lipgloss.NewStyle().Background(cBad).Foreground(cOnFill).Bold(true).Render(" AF ")
	}
	return fg(cDim).Render("onbekend")
}

// meter: klankvlak op lug (dBFS, -60..0) as 'n balk. Stilte kry die woord
// STIL, nie net 'n kleur nie.
// ponytail: status word elke 2 s gelees, so dit is 'n vlak-aanwyser, nie 'n
// regte VU-meter nie; vinniger as dit vra 'n eie strook van Liquidsoap af.
func meter(db string, width int) string {
	v, err := strconv.ParseFloat(db, 64)
	if err != nil {
		return fg(cDim).Render("onbekend")
	}
	n := int((v + 60) / 60 * float64(width))
	n = max(0, min(width, n))
	c, word := cOK, ""
	if v < -50 {
		c, word = cWarn, "  STIL"
	}
	return fg(c).Render(strings.Repeat("█", n)) + fg(cDim).Render(strings.Repeat("░", width-n)) +
		fmt.Sprintf("  %3.0f dB", v) + fg(c).Bold(true).Render(word)
}

// sinceText: "sedert 06:12 (3 u 45 min)" uit 'n epoch-tydstempel.
func sinceText(epoch string) string {
	sec, err := strconv.ParseInt(epoch, 10, 64)
	if err != nil {
		return ""
	}
	t := time.Unix(sec, 0)
	d := time.Since(t)
	when := t.Format("15:04")
	if d >= 24*time.Hour {
		when = t.Format("2 Jan 15:04")
	}
	days, hrs, mins := int(d.Hours())/24, int(d.Hours())%24, int(d.Minutes())%60
	var dur string
	switch {
	case days > 0:
		dur = fmt.Sprintf("%d d %d u", days, hrs)
	case hrs > 0:
		dur = fmt.Sprintf("%d u %d min", hrs, mins)
	default:
		dur = fmt.Sprintf("%d min", mins)
	}
	return "sedert " + when + " (" + dur + ")"
}

func signal(n string) string {
	b, _ := strconv.Atoi(n)
	out := ""
	for i := 0; i < 5; i++ {
		if i < b {
			out += fg(cOK).Render("█")
		} else {
			out += fg(cDim).Render("░")
		}
	}
	return out + " " + n + "/5"
}

// alert: die een ding wat die operateur nou moet weet, en wat om te doen.
func (m model) alert() (string, lipgloss.Color) {
	switch {
	case m.s["fout"] != "":
		return "Kan nie die status lees nie: " + m.s["fout"], cBad
	case m.get("source") == "noodmusiek":
		return "Noodmusiek speel: geen stroom nie. " + m.fix("Kyk NETWERK, of druk W om bron te wissel."), cWarn
	case m.get("down") != "":
		return "Diens af: " + m.get("down") + ". " + m.fix("Druk H om die radio te herbegin."), cBad
	case m.get("primary_ok") == "nee":
		return "Privaat lyn af: die sender loop op die 4G-modem en gebruik data.", cWarn
	}
	return "", ""
}

// onAir: wat op lug is, sy kleur en die bronketting.
func (m model) onAir() (string, lipgloss.Color, string) {
	src := m.get("source")
	airC, airName := cBad, "ONBEKEND"
	var chain []string
	for _, s := range sources {
		// ateljee: af = nie ingestel nie (weg uit die ketting), wag = BUTTM stuur nie.
		if s.id == "ateljee" && s.id != src {
			switch m.get("studio") {
			case "af":
				continue
			case "wag":
				chain = append(chain, fg(cDim).Render(s.name+" (wag vir BUTTM)"))
				continue
			}
		}
		if s.id == src {
			airName, airC = s.name, cOK
			if s.id == "noodmusiek" {
				airC = cWarn
			}
			chain = append(chain, lipgloss.NewStyle().Background(airC).Foreground(cOnFill).Bold(true).Render("["+s.name+"]"))
		} else {
			chain = append(chain, fg(cDim).Render(s.name))
		}
	}
	return airName, airC, strings.Join(chain, fg(cDim).Render(g(" › ", " > ")))
}

func (m model) clock() string {
	if m.dry {
		return "PROEFMODUS  " + time.Now().Format("15:04")
	}
	return time.Now().Format("15:04")
}

// health: drie kolomme, gegroepeer deur spasie eerder as rame.
func (m model) health(w int) string {
	lbl := func(s string) string { return fg(cDim).Width(12).Render(s) }
	head := func(s string) string { return bold.Render(s) }
	net := []string{head("NETWERK"),
		lbl("Privaat lyn") + state(m.get("primary_ok")),
		lbl("4G-rugsteun") + state(m.get("backup_ok")),
		lbl("Aktief") + map[string]string{"primary": "lyn", "backup": fg(cWarn).Render("4G-modem")}[m.get("active")]}
	cw := (w - 2) / 3
	modemNet := m.get("modem_provider") + " " + m.get("modem_net")
	if lipgloss.Width(modemNet) > cw-4-12 { // smal: net die verskaffer
		modemNet = m.get("modem_provider")
	}
	modem := []string{head("MODEM"),
		lbl("Sein") + signal(m.get("modem_bars")),
		lbl("Netwerk") + modemNet,
		lbl("Data/maand") + m.get("modem_month_mb") + " MB"}
	svc := m.get("services_up") + "/" + m.get("services_total") + " aan"
	if m.get("down") != "" {
		svc = fg(cBad).Bold(true).Render(svc)
	}
	sys := []string{head("STELSEL"),
		lbl("Dienste") + svc,
		lbl("Op vir") + m.get("uptime"),
		lbl("Skyf vry") + m.get("disk_free")}
	// Drie kaarte wat saam die volle breedte vul.
	card := func(lines []string, width int) string {
		return lipgloss.NewStyle().Border(lipgloss.NormalBorder()).BorderForeground(cDim).
			Padding(0, 1).Width(width - 2).Render(strings.Join(cut(lines, width-4), "\n"))
	}
	return lipgloss.JoinHorizontal(lipgloss.Top, card(net, cw), " ", card(modem, cw), " ", card(sys, w-2-2*cw))
}

// fill sit die voet onderaan die skerm.
func (m model) fill(top []string, foot string) string {
	t := strings.Join(top, "\n")
	if pad := m.h - lipgloss.Height(t) - lipgloss.Height(foot); pad > 0 {
		t += strings.Repeat("\n", pad)
	}
	return t + "\n" + foot
}

// fixKey: die hoofskerm-sleutel wat die huidige waarskuwing regstel.
func (m model) fixKey() string {
	switch {
	case m.s["fout"] != "":
		return ""
	case m.get("source") == "noodmusiek":
		return "w"
	case m.get("down") != "":
		return "h"
	}
	return ""
}

// fix: die regstel-wenk; die sneltoetse werk net op die hoofskerm.
func (m model) fix(main string) string {
	if m.menu {
		return "Esc: terug na die hoofskerm."
	}
	return main
}

func (m model) View() string {
	if m.w == 0 {
		return ""
	}
	if m.menu {
		return m.menuView(m.w)
	}
	return m.mainView(m.w)
}

// mainView: die hoofskerm doen een ding: wys wat op lug is en wat om te doen.
func (m model) mainView(w int) string {
	airName, airC, chain := m.onAir()
	inner := w - 6 // rand 2 + opvulling 4
	top := bold.Foreground(airC).Render("OP LUG   " + strings.ToUpper(airName))
	if m.get("override") != "" { // wissel bron is vasgepen: outomaties is af
		top += "  " + lipgloss.NewStyle().Background(cWarn).Foreground(cOnFill).Bold(true).Render(" HANDMATIG ")
	}
	if since := sinceText(m.get("on_air_since")); since != "" {
		top += fg(cDim).Width(inner - lipgloss.Width(top)).Align(lipgloss.Right).Render(since)
	}
	body := top
	if np := m.get("now_playing"); np != "" {
		body += "\n" + fg(cDim).Render("Nou   ") + ansi.Truncate(np, inner-6, g("…", "..."))
	}
	if db := m.get("level_db"); db != "" {
		body += "\n" + fg(cDim).Render("Klank ") + meter(db, inner-14)
	}
	body += "\n\n" + chain
	if m.get("source") == "primer" {
		body += "\n" + fg(cDim).Render(m.get("stream_url"))
	}
	var b []string
	b = append(b, lipgloss.NewStyle().Border(lipgloss.NormalBorder()).BorderForeground(airC).
		Padding(0, 2).Width(w-2).Render(body))
	a, c := m.alert()
	allOK := a == ""
	if a == "" {
		a, c = "Alles werk.", cOK
	}
	b = append(b, " "+fg(c).Bold(true).Render(ansi.Truncate(a, w-1, g("…", "..."))), "", m.health(w))
	if m.mode != normal && m.mode != busy {
		b = append(b, "")
		b = append(b, m.body(w)...)
	}

	// Kop: groot logo as daar plek is, anders een reël.
	foot := m.footer(w)
	name := firstNonEmpty(m.get("station"), "Radio")
	clock := lipgloss.NewStyle().Foreground(cDim).Width(w).Align(lipgloss.Right).Render(m.clock())
	head := []string{bold.Foreground(cAccent).Render(strings.ToUpper(name)) + lipgloss.NewStyle().Foreground(cDim).
		Width(w-lipgloss.Width(name)).Align(lipgloss.Right).Render(m.clock())}
	// Groter logo net as daar nog ~5 gebeure-reëls onder pas.
	free := m.h - lipgloss.Height(strings.Join(b, "\n")) - lipgloss.Height(foot) - 2
	if big := fitLogo(name, w, free, 6); allOK && big != nil {
		head = []string{""} // bietjie lug bo die logo
		for _, l := range big {
			head = append(head, lipgloss.PlaceHorizontal(w, lipgloss.Center, l))
		}
		head = append(head, clock)
	}
	// Gebeure vul die oorblywende plek, net as daar plek is.
	if m.mode == normal || m.mode == busy {
		used := len(head) + lipgloss.Height(strings.Join(b, "\n")) + lipgloss.Height(foot)
		if ev := m.events(w, m.h-used-2); len(ev) > 1 {
			b = append(b, "")
			b = append(b, ev...)
		}
	}
	return m.fill(append(head, b...), foot)
}

// events: die laaste bronwissels (tyd|van|na|rede), hoogstens max reëls.
func (m model) events(w, max int) []string {
	ev := m.get("event")
	if ev == "" || max < 2 {
		return nil
	}
	out := []string{bold.Render("GEBEURE")}
	for _, l := range strings.Split(ev, "\n") {
		f := strings.Split(l, "|")
		if len(out) >= max || len(f) < 3 {
			break
		}
		line := fg(cDim).Render(f[0]) + "  " + f[1] + fg(cDim).Render(g(" → ", " -> ")) + f[2]
		if len(f) > 3 && f[3] != "" {
			line += fg(cDim).Render("   " + f[3])
		}
		out = append(out, ansi.Truncate(line, w, g("…", "...")))
	}
	return out
}

// menuView: die volle kieslys, met die status tot een reël gekrimp.
func (m model) menuView(w int) string {
	airName, airC, _ := m.onAir()
	left := bold.Foreground(cAccent).Render(strings.ToUpper(firstNonEmpty(m.get("station"), "Radio"))) +
		"   " + bold.Foreground(airC).Render("OP LUG: "+airName)
	head := []string{left + lipgloss.NewStyle().Foreground(cDim).Width(w-lipgloss.Width(left)).Align(lipgloss.Right).Render(m.clock())}
	var b []string
	if a, c := m.alert(); a != "" {
		b = append(b, fg(c).Bold(true).Render(ansi.Truncate(a, w, g("…", "..."))))
	}
	var tb []string
	for i, t := range tabs {
		st := lipgloss.NewStyle().Padding(0, 1)
		switch {
		case i == m.tab && t.danger:
			st = st.Background(cBad).Foreground(cOnFill).Bold(true)
		case i == m.tab:
			st = st.Background(cAccent).Foreground(cOnFill).Bold(true)
		case t.danger:
			st = st.Foreground(cBad)
		default:
			st = st.Foreground(cDim)
		}
		tb = append(tb, st.Render(t.name))
	}
	b = append(b, "", strings.Join(tb, ""), "")
	b = append(b, m.body(w)...)

	// Logo bo-aan as daar plek is; OP LUG en horlosie dan op een reël daaronder.
	foot := m.footer(w)
	if a, _ := m.alert(); a != "" {
		// Fout: geen logo nie; die rye gaan na die waarskuwing.
	} else if big := fitLogo(firstNonEmpty(m.get("station"), "Radio"), w,
		m.h-lipgloss.Height(strings.Join(b, "\n"))-lipgloss.Height(foot)-2, 0); big != nil {
		air := bold.Foreground(airC).Render("OP LUG: " + airName)
		head = []string{""} // bietjie lug bo die logo
		for _, l := range big {
			head = append(head, lipgloss.PlaceHorizontal(w, lipgloss.Center, l))
		}
		head = append(head, air+lipgloss.NewStyle().Foreground(cDim).Width(w-lipgloss.Width(air)).Align(lipgloss.Right).Render(m.clock()))
	}
	return m.fill(append(head, b...), foot)
}

func (m model) body(w int) []string {
	it := m.cur()
	switch m.mode {
	case asking:
		out := []string{}
		if m.hint != "" {
			out = append(out, fg(cDim).Render(m.hint), "")
		}
		lc := cAccent
		if tabs[m.tab].danger {
			lc = cBad
		}
		if len(it.args) > 1 && desc[it.args[1]] != "" {
			out = append(out, fg(cDim).Width(w).Render(desc[it.args[1]]), "")
		}
		out = append(out, bold.Foreground(lc).Render(it.ask), m.in.View())
		return out
	case confirming:
		return []string{bold.Foreground(cWarn).Width(w).Render(it.confirm)}
	case choosing:
		out := []string{bold.Render(it.label + ":")}
		for i, c := range it.choices {
			out = append(out, m.row(i, c.label, i == m.csel, w/2))
		}
		return out
	}

	items := m.items()
	rows := len(items)
	cols := 1
	if rows > 7 {
		cols, rows = 2, (len(items)+1)/2
	}
	cw := w / cols
	var colsOut []string
	for c := 0; c < cols; c++ {
		var lines []string
		for r := 0; r < rows; r++ {
			i := c*rows + r
			if i >= len(items) {
				break
			}
			label := items[i].label
			if v := m.current(items[i]); v != "" {
				lw := 20
				label = lipgloss.NewStyle().Width(lw).Render(label) +
					fg(cDim).Render(ansi.Truncate(v, max(cw-2-6-lw, 4), g("…", "...")))
			}
			if t := items[i].tog; t != nil {
				st, done := m.togs[i]
				switch {
				case !done:
					label += fg(cDim).Render(g("  …", "  ..."))
				case st == t.offWord:
					label += "  " + fg(cWarn).Bold(true).Render(t.offLbl)
				default:
					label += "  " + fg(cDim).Render(t.onLb)
				}
			}
			lines = append(lines, m.row(i, label, i == m.sel && m.mode == normal, cw-2))
		}
		colsOut = append(colsOut, lipgloss.NewStyle().Width(cw).Render(strings.Join(lines, "\n")))
	}
	out := []string{lipgloss.JoinHorizontal(lipgloss.Top, colsOut...)}
	if len(it.args) > 1 && desc[it.args[1]] != "" && m.out == "" {
		out = append(out, "", fg(cDim).Width(w).Render(desc[it.args[1]]))
	}
	if m.out != "" {
		out = append(out, "", lipgloss.NewStyle().Width(w).MaxHeight(8).Render(m.out))
	}
	return out
}

// row: geselekteerde ry kry 'n merker (›) én 'n kleurvlak, nie net kleur nie.
func (m model) row(i int, label string, selected bool, width int) string {
	n := fmt.Sprintf("%2d", i+1)
	if !selected {
		return "  " + fg(cDim).Render(n) + "  " + label
	}
	c := cAccent
	if tabs[m.tab].danger {
		c = cBad
	}
	plain := lipgloss.NewStyle().Inline(true).Render(label)
	return lipgloss.NewStyle().Background(c).Foreground(cOnFill).Bold(true).Width(width).
		Render(g("› ", "> ") + n + "  " + ansi.Strip(plain))
}

// cut: kap elke reël af sodat 'n smal kaart nie omvou nie.
func cut(lines []string, w int) []string {
	out := make([]string, len(lines))
	for i, l := range lines {
		out[i] = ansi.Truncate(l, w, g("…", "..."))
	}
	return out
}

// keycap: sleutel as 'n gevulde knoppie; die hakies bly sodat dit sonder
// kleur steeds as 'n sleutel lees.
func keycap(k string) string {
	return lipgloss.NewStyle().Background(cAccent).Foreground(cOnFill).Bold(true).Render("[" + strings.ToUpper(k) + "]")
}

func (m model) footer(w int) string {
	var line string
	switch {
	case m.mode == busy:
		line = fg(cAccent).Render(fmt.Sprintf("Besig: %s "+g("…", "...")+" %d s", m.busyLbl, int(time.Since(m.busyAt).Seconds())))
	case m.busyLbl != "":
		line = fg(cAccent).Render("Stoor " + g("…", "..."))
	case m.msg != "":
		mark, c := g("✓ ", "OK: "), cOK
		if !m.msgOK {
			mark, c = g("✗ ", "FOUT: "), cBad
		}
		line = fg(c).Render(ansi.Truncate(mark+m.msg, w, g("…", "...")))
	}
	keys := map[mode]string{
		normal:     g("◄ ►", "Pyltjies <>") + " oortjie   " + g("▲ ▼", "^v") + " of nommer kies   Enter doen   Q uit",
		asking:     "Enter stoor   Esc kanselleer",
		confirming: "J ja   N nee",
		choosing:   g("▲ ▼", "^v") + " of nommer kies   Enter wissel   Esc kanselleer",
		busy:       "Wag asseblief " + g("…", "..."),
	}[m.mode]
	if m.mode == normal && !m.menu {
		var parts []string
		fk := m.fixKey()
		cap := func(k, l string) string {
			if fk != "" && k != fk { // net die regstel-sleutel bly gevul
				return fg(cDim).Render("[" + strings.ToUpper(k) + "] " + l)
			}
			return keycap(k) + " " + l
		}
		for _, h := range hot {
			parts = append(parts, cap(h.key, h.label))
		}
		keys = strings.Join(parts, "  ") + "  " + cap("m", "Meer") + "  " +
			fg(cDim).Render("[Q] Uit")
		return line + "\n" + ansi.Truncate(keys, w, "")
	}
	if m.mode == normal {
		keys = g("◄ ►", "<>") + " oortjie   " + g("▲ ▼", "^v") + " of nommer kies   Enter doen   Esc terug   Q uit"
	}
	if m.mode == asking && m.cur().exact != "" {
		keys = "Enter verwyder   Esc kanselleer"
	}
	if line != "" {
		return line + "\n" + fg(cDim).Render(keys)
	}
	return "\n" + fg(cDim).Render(keys)
}

func main() {
	flag.Parse()
	m := model{dry: *kvFile != "", togs: map[int]string{}, dryTogs: map[int]bool{}}
	m.s, m.read = readStatus(), time.Now()
	if _, err := tea.NewProgram(m, tea.WithAltScreen()).Run(); err != nil {
		fmt.Println(err)
		os.Exit(1)
	}
}
