package main

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

var recorded = map[string]string{
	"session.list":   `{"sessions":[{"session_id":"session:1","label":"work"}]}`,
	"session.view":   `{"windows":[{"window_id":"window:1","label":"Window 1","focused_block_id":"block:1","layers":[{"blocks":[{"block_id":"block:1","label":"shell","creator_name":"com.superlogical.terminal"},{"block_id":"block:2","label":"Notes","creator_name":"com.example.notes"},{"block_id":"block:3","label":"Panes","creator_name":"com.github.rin2yh.pane-picker-go"}]}]}]}`,
	"program_status": `{"records":[]}`,
	"title":          `{"title":""}`,
	"process":        `{"last_exit":null,"home":"/home/me","foreground":{"name":"vim","cwd":"/home/me/src"}}`,
}

func fakeCall(method string, args, result any) error {
	if method == "block.method" {
		method = args.(map[string]any)["method"].(string)
	}
	return json.Unmarshal([]byte(recorded[method]), result)
}

func TestSessionsDescribesPanesAndLeavesOutThePicker(t *testing.T) {
	sessions, err := rexSource{call: fakeCall, exclude: creatorName}.Sessions()
	if err != nil {
		t.Fatal(err)
	}
	want := []Pane{
		{ID: "block:1", Title: "vim", Detail: "~/src", Focused: true},
		{ID: "block:2", Title: "Notes"},
	}
	got := sessions[0].Tabs[0].Panes
	if len(got) != len(want) {
		t.Fatalf("got %d panes, want %d", len(got), len(want))
	}
	for i := range want {
		if got[i] != want[i] {
			t.Errorf("pane %d is %+v, want %+v", i, got[i], want[i])
		}
	}
}

func TestSessionsReportsAFailedCall(t *testing.T) {
	failing := func(string, any, any) error { return errors.New("no server") }
	if _, err := (rexSource{call: failing}).Sessions(); err == nil {
		t.Error("Sessions returned no error")
	}
}

func TestRows(t *testing.T) {
	got := rows([]Session{{Label: "work", Tabs: []Tab{{Label: "Window 1", Panes: []Pane{
		{Title: "vim", Detail: "~/src", Focused: true},
		{Title: "claude", State: "working"},
	}}}}})
	want := []string{"▾ work", "  ▾ Window 1", "    * vim  ~/src", "      claude [working]"}
	if len(got) != len(want) {
		t.Fatalf("got %d rows, want %d", len(got), len(want))
	}
	for i := range want {
		if got[i].text != want[i] {
			t.Errorf("row %d is %q, want %q", i, got[i].text, want[i])
		}
	}
}

func TestFitCutsAtTheColumnAndCountsWideCharactersAsTwo(t *testing.T) {
	tests := []struct {
		text    string
		columns int
		want    string
	}{
		{"abcdef", 4, "abcd"},
		{"abc", 4, "abc"},
		{"日本語", 5, "日本"},
		{"a日本", 2, "a"},
	}
	for _, tt := range tests {
		if got := fit(tt.text, tt.columns); got != tt.want {
			t.Errorf("fit(%q, %d) is %q, want %q", tt.text, tt.columns, got, tt.want)
		}
	}
}

func TestKeysMoveTheCursorWithinTheListAndQuitOnQ(t *testing.T) {
	p := &picker{rows: make([]row, 3), loaded: make(chan result, 1), fetching: true}
	if p.keys([]byte("jjjj")); p.cursor != 2 {
		t.Errorf("after jjjj the cursor is %d, want 2", p.cursor)
	}
	if p.keys([]byte("k\x1b[A\x1b[A")); p.cursor != 0 {
		t.Errorf("after three ups the cursor is %d, want 0", p.cursor)
	}
	if p.keys([]byte("\x1b[B")); p.cursor != 1 {
		t.Errorf("after down the cursor is %d, want 1", p.cursor)
	}
	if !p.keys([]byte("q")) {
		t.Error("q did not quit")
	}
}

func TestFrameScrollsToTheCursorAndShowsTheFooter(t *testing.T) {
	p := &picker{size: blockplugin.Size{Columns: 20, Rows: 3}, cursor: 3}
	for _, text := range []string{"one", "two", "three", "four"} {
		p.rows = append(p.rows, row{text: text})
	}
	frame := p.frame()
	for _, want := range []string{"three", "\x1b[7mfour\x1b[0m", "j/k move"} {
		if !strings.Contains(frame, want) {
			t.Errorf("the frame lacks %q: %q", want, frame)
		}
	}
	if strings.Contains(frame, "one") || strings.Contains(frame, "two") {
		t.Errorf("the frame shows rows above the window: %q", frame)
	}
}
