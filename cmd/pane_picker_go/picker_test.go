package main

import (
	"encoding/json"
	"errors"
	"slices"
	"strings"
	"testing"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

var recorded = map[string]string{
	"session.list":   `{"sessions":[{"session_id":"session:1","label":"work"}]}`,
	"session.view":   `{"windows":[{"window_id":"window:1","label":"Window 0b026ec7","focused_block_id":"block:1","layers":[{"blocks":[{"block_id":"block:1","label":"shell","creator_name":"com.superlogical.terminal"},{"block_id":"block:2","label":"Notes","creator_name":"com.example.notes"},{"block_id":"block:3","label":"Panes","creator_name":"com.github.rin2yh.pane-picker-go"}]}]}]}`,
	"program_status": `{"records":[]}`,
	"title":          `{"title":""}`,
	"process":        `{"last_exit":null,"home":"/home/me","foreground":{"name":"vim","cwd":"/home/me/src"}}`,
}

func fakeRun(calls *[]string) runner {
	return func(args ...string) ([]byte, error) {
		*calls = append(*calls, strings.Join(args, " "))
		if args[0] != "api" {
			return nil, nil
		}
		method := args[2]
		if method == "block.method" {
			var call struct {
				Method string `json:"method"`
			}
			if err := json.Unmarshal([]byte(args[3]), &call); err != nil {
				return nil, err
			}
			method = call.Method
		}
		reply, ok := recorded[method]
		if !ok {
			reply = "{}"
		}
		return []byte(reply), nil
	}
}

func TestSessionsDescribesPanesAndLeavesOutThePicker(t *testing.T) {
	var calls []string
	sessions, err := rexSource{run: fakeRun(&calls), exclude: creatorName}.Sessions()
	if err != nil {
		t.Fatal(err)
	}
	want := []Pane{
		{ID: "block:1", Title: "vim", Detail: "~/src", Focused: true},
		{ID: "block:2", Title: "Notes"},
	}
	if got := sessions[0].Tabs[0].Panes; !slices.Equal(got, want) {
		t.Errorf("panes are %+v, want %+v", got, want)
	}
	if name := sessions[0].Tabs[0].name(); name != "vim" {
		t.Errorf("a tab with a default label is named %q, want its focused pane's title", name)
	}
}

func TestSessionsReportsAFailedCall(t *testing.T) {
	failing := func(...string) ([]byte, error) { return nil, errors.New("no server") }
	if _, err := (rexSource{run: failing}).Sessions(); err == nil {
		t.Error("Sessions returned no error")
	}
}

func TestJumpFocusesTheBlockAndSelectsItsWindowOnTheClient(t *testing.T) {
	var calls []string
	source := rexSource{run: fakeRun(&calls)}
	if err := source.Jump(Target{"session:1", "window:1", "block:1"}, "client:1"); err != nil {
		t.Fatal(err)
	}
	want := []string{
		`api call session.focus_block {"block_id":"block:1","session_id":"session:1"}`,
		`-C client:1 do session.select session_id=session:1 window_id=window:1`,
	}
	if !slices.Equal(calls, want) {
		t.Errorf("Jump ran %q, want %q", calls, want)
	}
}

func TestJumpWithoutAClientOnlyFocusesTheBlock(t *testing.T) {
	var calls []string
	if err := (rexSource{run: fakeRun(&calls)}).Jump(Target{"session:1", "window:1", "block:1"}, ""); err != nil {
		t.Fatal(err)
	}
	if len(calls) != 1 {
		t.Errorf("Jump ran %q, want the focus call only", calls)
	}
}

var sample = []Session{
	{ID: "s1", Label: "work", Tabs: []Tab{
		{ID: "w1", Label: "editor", Panes: []Pane{
			{ID: "b1", Title: "vim", Detail: "~/src", Focused: true},
			{ID: "b2", Title: "claude", State: "working"},
		}},
		{ID: "w2", Label: "Window abc123", Panes: []Pane{{ID: "b3", Title: "htop"}}},
	}},
	{ID: "s2", Label: "日本語", Tabs: []Tab{
		{ID: "w3", Label: "logs", Panes: []Pane{{ID: "b4", Title: "tail", State: "done"}}},
	}},
}

func texts(list []row) []string {
	var out []string
	for _, r := range list {
		out = append(out, r.plain())
	}
	return out
}

func TestRows(t *testing.T) {
	tests := []struct {
		name      string
		collapsed map[string]bool
		filter    string
		want      []string
	}{
		{
			name: "lists sessions, numbered tabs, and panes",
			want: []string{"▾ ■ work", "  ▾ 1. editor", "      • vim ~/src", "      ★ claude working", "  ▾ 2. htop", "      • htop", "▾ ■ 日本語", "  ▾ 1. logs", "      ★ tail done"},
		},
		{
			name:      "a folded tab shows its pane count",
			collapsed: map[string]bool{"w1": true},
			want:      []string{"▾ ■ work", "  ▸ 1. editor (2 panes)", "  ▾ 2. htop", "      • htop", "▾ ■ 日本語", "  ▾ 1. logs", "      ★ tail done"},
		},
		{
			name:      "a folded session shows its tab count",
			collapsed: map[string]bool{"s1": true},
			want:      []string{"▸ ■ work (2 tabs)", "▾ ■ 日本語", "  ▾ 1. logs", "      ★ tail done"},
		},
		{
			name:      "a filter keeps matching panes with their headers and opens folds",
			collapsed: map[string]bool{"s1": true},
			filter:    "CLA work",
			want:      []string{"▾ ■ work", "  ▾ 1. editor", "      ★ claude working"},
		},
		{
			name:   "a filter matches session and tab names too",
			filter: "日本 logs",
			want:   []string{"▾ ■ 日本語", "  ▾ 1. logs", "      ★ tail done"},
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := texts(rows(sample, tt.collapsed, tt.filter)); !slices.Equal(got, tt.want) {
				t.Errorf("rows are\n%q\nwant\n%q", got, tt.want)
			}
		})
	}
}

func TestRenderCutsAtTheColumnAndCountsWideCharactersAsTwo(t *testing.T) {
	r := row{spans: []span{{"ab日本", "1"}, {" tail", "2"}}}
	tests := []struct {
		columns  int
		selected bool
		want     string
	}{
		{20, false, "\x1b[1mab日本\x1b[0m\x1b[2m tail\x1b[0m"},
		{5, false, "\x1b[1mab日\x1b[0m"},
		{8, false, "\x1b[1mab日本\x1b[0m\x1b[2m t\x1b[0m"},
		{8, true, "\x1b[7mab日本 t\x1b[0m"},
	}
	for _, tt := range tests {
		if got := render(r, tt.columns, tt.selected); got != tt.want {
			t.Errorf("render at %d columns, selected %v, is %q, want %q", tt.columns, tt.selected, got, tt.want)
		}
	}
}

func TestKeysReadsArrowsControlKeysAndText(t *testing.T) {
	got := keys([]byte("j\x1b[A\x1b[B\x1bOA\r \x7f\x03\x0e\t日\x1b[1;5C\x1b[D\x1b"))
	want := []string{"j", "up", "down", "up", "enter", "space", "backspace", "ctrl-c", "ctrl-n", "tab", "日", "left", "esc"}
	if !slices.Equal(got, want) {
		t.Errorf("keys are %q, want %q", got, want)
	}
}

type fakeRex struct {
	jumped []Target
	client string
	err    error
}

func (f *fakeRex) Sessions() ([]Session, error) { return sample, nil }

func (f *fakeRex) Jump(target Target, clientID string) error {
	f.jumped = append(f.jumped, target)
	f.client = clientID
	return f.err
}

func open(rex Rex) *picker {
	p := &picker{rex: rex, clientID: "client:1", keymap: defaultKeys, collapsed: map[string]bool{}, sessions: sample,
		size: blockplugin.Size{Columns: 80, Rows: 12}, loaded: make(chan result, 1), fetching: true}
	p.rebuild("")
	p.fetching = false
	return p
}

func (p *picker) typeKeys(t *testing.T, input string) bool {
	t.Helper()
	for _, key := range keys([]byte(input)) {
		if p.press(key) {
			return true
		}
	}
	return false
}

func (p *picker) current() string {
	return p.rows[p.cursor].plain()
}

func TestPressMovesFoldsAndJumpsBetweenSessions(t *testing.T) {
	steps := []struct {
		input string
		want  string
	}{
		{"jj", "      • vim ~/src"},
		{"G", "      ★ tail done"},
		{"g", "      ★ tail done"},
		{"g", "▾ ■ work"},
		{"l", "▾ ■ 日本語"},
		{"l", "▾ ■ 日本語"},
		{"j", "  ▾ 1. logs"},
		{"h", "▾ ■ 日本語"},
		{"h", "▾ ■ work"},
		{"jj ", "  ▸ 1. editor (2 panes)"},
		{" j", "      • vim ~/src"},
		{"M", "▸ ■ work (2 tabs)"},
		{"j", "▸ ■ 日本語 (1 tabs)"},
		{"R", "▾ ■ 日本語"},
		{"kkkkkkkkkkkkk", "▾ ■ work"},
	}
	p := open(&fakeRex{})
	for _, step := range steps {
		if p.typeKeys(t, step.input) {
			t.Fatalf("%q closed the picker", step.input)
		}
		if got := p.current(); got != step.want {
			t.Fatalf("after %q the cursor is on %q, want %q", step.input, got, step.want)
		}
	}
}

func TestPressSelectsThePaneAndCloses(t *testing.T) {
	rex := &fakeRex{}
	p := open(rex)
	if !p.typeKeys(t, "jjj\r") {
		t.Fatal("enter did not close the picker")
	}
	want := Target{"s1", "w1", "b2"}
	if len(rex.jumped) != 1 || rex.jumped[0] != want || rex.client != "client:1" {
		t.Errorf("jumped to %+v as %q, want %+v as client:1", rex.jumped, rex.client, want)
	}
}

func TestPressOnAHeaderSelectsItsFocusedPane(t *testing.T) {
	rex := &fakeRex{}
	if !open(rex).typeKeys(t, "\r") {
		t.Fatal("enter did not close the picker")
	}
	if want := (Target{"s1", "w1", "b1"}); rex.jumped[0] != want {
		t.Errorf("jumped to %+v, want %+v", rex.jumped[0], want)
	}
}

func TestPressKeepsThePickerOpenWhenTheJumpFails(t *testing.T) {
	p := open(&fakeRex{err: errors.New("Remote Control is off")})
	if p.typeKeys(t, "\r") {
		t.Fatal("the picker closed")
	}
	if !strings.Contains(p.frame(), "Error: Remote Control is off") {
		t.Errorf("the frame lacks the error: %q", p.frame())
	}
	p.typeKeys(t, "j")
	if strings.Contains(p.frame(), "Error:") {
		t.Errorf("the error stays after the next key: %q", p.frame())
	}
}

func TestFilterTypesKeysNarrowsTheListAndLeavesOnEsc(t *testing.T) {
	rex := &fakeRex{}
	p := open(rex)
	p.typeKeys(t, "/qj")
	if p.filter != "qj" || !strings.Contains(p.frame(), "/ qj") {
		t.Fatalf("the filter is %q and the frame %q", p.filter, p.frame())
	}
	p.typeKeys(t, "\x7f\x7fhtop")
	if got, want := texts(p.rows), []string{"▾ ■ work", "  ▾ 2. htop", "      • htop"}; !slices.Equal(got, want) {
		t.Fatalf("rows are %q, want %q", got, want)
	}
	p.typeKeys(t, "\x1b")
	if p.filtering || len(p.rows) != 9 {
		t.Fatalf("after esc the picker filters %v and has %d rows", p.filtering, len(p.rows))
	}
	if !p.typeKeys(t, "/tail\x1b[B\x1b[B\r") || rex.jumped[0] != (Target{"s2", "w3", "b4"}) {
		t.Errorf("enter in the filter jumped to %+v", rex.jumped)
	}
}

func TestFrameScrollsToTheCursorAndShowsFooterAndHelp(t *testing.T) {
	p := open(&fakeRex{})
	p.size.Rows = 4
	p.typeKeys(t, "G")
	frame := p.frame()
	for _, want := range []string{"1. logs", "\x1b[7m      ★ tail done\x1b[0m", "Select: enter | Session: l/h | Filter: / | Quit: q | Help: ?"} {
		if !strings.Contains(frame, want) {
			t.Errorf("the frame lacks %q: %q", want, frame)
		}
	}
	if strings.Contains(frame, "editor") {
		t.Errorf("the frame shows rows above the window: %q", frame)
	}
	p.typeKeys(t, "?")
	for _, want := range []string{"Move: j/k | Top/Bottom: gg/G | Toggle: space", "Open/Close all: R/M | Refresh: r"} {
		if !strings.Contains(p.frame(), want) {
			t.Errorf("the help drawer lacks %q: %q", want, p.frame())
		}
	}
	p.typeKeys(t, "?")
	p.size.Columns = 30
	if got := p.status(); !slices.Equal(got, []string{"Help: ?"}) {
		t.Errorf("a narrow footer is %q, want the help key only", got)
	}
	p.typeKeys(t, "?")
	want := []string{
		"Select: enter | Session: l/h",
		"Filter: / | Quit: q",
		"Move: j/k | Top/Bottom: gg/G",
		"Toggle: space",
		"Open/Close all: R/M",
		"Refresh: r",
		"Help: ?",
	}
	if got := p.status(); !slices.Equal(got, want) {
		t.Errorf("a narrow help drawer is %q, want %q", got, want)
	}
}

func TestFrameKeepsControlCharactersOffTheTerminal(t *testing.T) {
	p := open(&fakeRex{})
	p.sessions = []Session{{ID: "s1", Label: "work", Tabs: []Tab{
		{ID: "w1", Label: "editor", Panes: []Pane{{ID: "b1", Title: "vim", State: "working", Detail: "line one\nline\x1b[2Jtwo"}}},
	}}}
	p.rebuild("")
	p.notice = "Error: no server\nUsage: rex"
	frame := p.frame()
	for _, want := range []string{"line one line [2Jtwo", "Error: no server Usage: rex"} {
		if !strings.Contains(frame, want) {
			t.Errorf("the frame lacks %q: %q", want, frame)
		}
	}
}

func TestSessionsSkipsASessionItCannotView(t *testing.T) {
	var calls []string
	run := fakeRun(&calls)
	source := rexSource{exclude: creatorName, run: func(args ...string) ([]byte, error) {
		if args[2] == "session.list" {
			return []byte(`{"sessions":[{"session_id":"session:0","label":"gone"},{"session_id":"session:1","label":"work"}]}`), nil
		}
		if args[2] == "session.view" && strings.Contains(args[3], "session:0") {
			return nil, errors.New("no such session")
		}
		return run(args...)
	}}
	sessions, err := source.Sessions()
	if err != nil {
		t.Fatal(err)
	}
	if len(sessions) != 1 || sessions[0].ID != "session:1" {
		t.Errorf("sessions are %+v, want session:1 only", sessions)
	}
}

func TestSettingsReplaceTheKeys(t *testing.T) {
	settings := `{"keys":{"ctrl-n":"down","ctrl-p":"up","esc":"quit","dd":"last","enter":"select","j":false}}`
	p := open(&fakeRex{})
	p.keymap = parseKeymap(json.RawMessage(settings))
	steps := []struct {
		input string
		want  string
	}{
		{"\x0e\x0e", "      • vim ~/src"},
		{"\x10", "  ▾ 1. editor"},
		{"jG", "  ▾ 1. editor"},
		{"d", "  ▾ 1. editor"},
		{"d", "      ★ tail done"},
		{"\x1b[A", "  ▾ 1. logs"},
	}
	for _, step := range steps {
		if p.typeKeys(t, step.input) {
			t.Fatalf("%q closed the picker", step.input)
		}
		if got := p.current(); got != step.want {
			t.Fatalf("after %q the cursor is on %q, want %q", step.input, got, step.want)
		}
	}
	want := []string{"Select: enter | Quit: esc", "Move: ctrl-n/ctrl-p | Top/Bottom: dd"}
	if got := p.status(); !slices.Equal(got, want) {
		t.Errorf("the footer is %q, want %q", got, want)
	}
	if !p.typeKeys(t, "\x1b") {
		t.Error("esc did not quit")
	}
}

func TestClientPrefersTheOneInTheOptions(t *testing.T) {
	block := blockplugin.Block{ClientID: "client:1"}
	if got := client(block); got != "client:1" {
		t.Errorf("without options the client is %q, want the caller", got)
	}
	block.Options = json.RawMessage(`{"client_id":"client:9"}`)
	if got := client(block); got != "client:9" {
		t.Errorf("with options the client is %q, want client:9", got)
	}
}

func TestParseKeymapFallsBackToTheDefaults(t *testing.T) {
	for _, settings := range []string{"", "null", "{}", `{"keys":null}`} {
		if got := parseKeymap(json.RawMessage(settings)); len(got) != len(defaultKeys) {
			t.Errorf("settings %q give %d keys, want the defaults", settings, len(got))
		}
	}
}
