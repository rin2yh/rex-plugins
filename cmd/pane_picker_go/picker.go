package main

import (
	"encoding/json"
	"fmt"
	"slices"
	"strings"
	"unicode/utf8"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

var defaultKeys = map[string]string{
	"j":     "down",
	"k":     "up",
	"gg":    "first",
	"G":     "last",
	"l":     "next_session",
	"h":     "prev_session",
	"space": "toggle",
	"R":     "open_all",
	"M":     "close_all",
	"enter": "select",
	"/":     "filter",
	"q":     "quit",
	"r":     "refresh",
	"?":     "help",
}

var builtinKeys = map[string]string{
	"down":   "down",
	"up":     "up",
	"ctrl-c": "quit",
}

type hint struct {
	label   string
	actions []string
}

var mainHints = []hint{
	{"Select", []string{"select"}},
	{"Session", []string{"next_session", "prev_session"}},
	{"Filter", []string{"filter"}},
	{"Quit", []string{"quit"}},
}

var helpHint = hint{"Help", []string{"help"}}

var drawerHints = [][]hint{
	{{"Move", []string{"down", "up"}}, {"Top/Bottom", []string{"first", "last"}}, {"Toggle", []string{"toggle"}}},
	{{"Open/Close all", []string{"open_all", "close_all"}}, {"Refresh", []string{"refresh"}}},
}

type keymap map[string]string

func parseKeymap(settings json.RawMessage) keymap {
	var parsed struct {
		Keys map[string]any `json:"keys"`
	}
	if json.Unmarshal(settings, &parsed) != nil || parsed.Keys == nil {
		return defaultKeys
	}
	keys := keymap{}
	for key, action := range parsed.Keys {
		if name, ok := action.(string); ok {
			keys[key] = name
		}
	}
	return keys
}

func (k keymap) action(key string) string {
	if action, ok := k[key]; ok {
		return action
	}
	return builtinKeys[key]
}

func (k keymap) line(hints []hint) string {
	var parts []string
	for _, h := range hints {
		var bound []string
		for _, action := range h.actions {
			var keys []string
			for key, name := range k {
				if name == action {
					keys = append(keys, key)
				}
			}
			slices.Sort(keys)
			bound = append(bound, keys...)
		}
		if len(bound) > 0 {
			parts = append(parts, h.label+": "+strings.Join(bound, "/"))
		}
	}
	return strings.Join(parts, " | ")
}

func (k keymap) drawer() []string {
	var lines []string
	for _, hints := range drawerHints {
		if line := k.line(hints); line != "" {
			lines = append(lines, line)
		}
	}
	return lines
}

type picker struct {
	rex       Rex
	clientID  string
	keymap    keymap
	sessions  []Session
	collapsed map[string]bool
	filter    string
	filtering bool
	help      bool
	pending   string
	rows      []row
	cursor    int
	top       int
	size      blockplugin.Size
	notice    string
	loaded    chan result
	fetching  bool
}

type result struct {
	sessions []Session
	err      error
}

func client(block blockplugin.Block) string {
	var options struct {
		ClientID string `json:"client_id"`
	}
	if json.Unmarshal(block.Options, &options) == nil && options.ClientID != "" {
		return options.ClientID
	}
	return block.ClientID
}

func newPicker(rex Rex, block blockplugin.Block) blockplugin.UI {
	clientID, keys := client(block), parseKeymap(block.Settings)
	return func(t *blockplugin.Terminal) error {
		p := &picker{rex: rex, clientID: clientID, keymap: keys, collapsed: map[string]bool{}, size: t.Size, loaded: make(chan result, 1)}
		return p.run(t)
	}
}

func (p *picker) run(t *blockplugin.Terminal) error {
	if _, err := fmt.Fprint(t, "\x1b[?1049h\x1b[?25l"); err != nil {
		return err
	}
	p.refresh()
	for {
		if _, err := fmt.Fprint(t, p.frame()); err != nil {
			return err
		}
		select {
		case event, ok := <-t.Events:
			if !ok {
				return blockplugin.ErrStopped
			}
			if event.Resize != nil {
				p.size = *event.Resize
			}
			for _, key := range keys(event.Input) {
				if p.press(key) {
					return nil
				}
			}
		case r := <-p.loaded:
			p.fetching = false
			p.notice = ""
			if r.err != nil {
				p.notice = "Error: " + r.err.Error()
				continue
			}
			p.sessions = r.sessions
			p.rebuild(p.identity())
		}
	}
}

func (p *picker) refresh() {
	if p.fetching {
		return
	}
	p.fetching = true
	p.notice = "Loading…"
	go func() {
		sessions, err := p.rex.Sessions()
		p.loaded <- result{sessions, err}
	}()
}

func (p *picker) identity() string {
	if p.cursor < len(p.rows) {
		return p.rows[p.cursor].identity()
	}
	return ""
}

func (p *picker) rebuild(identity string) {
	p.rows = rows(p.sessions, p.collapsed, p.filter)
	for i, r := range p.rows {
		if r.identity() == identity {
			p.cursor = i
			return
		}
	}
	p.cursor = min(p.cursor, max(len(p.rows)-1, 0))
}

var escapes = map[byte]string{'A': "up", 'B': "down", 'C': "right", 'D': "left", 'H': "home", 'F': "end"}

func keys(input []byte) []string {
	var list []string
	for len(input) > 0 {
		b, size := input[0], 1
		switch {
		case b == 0x1b && len(input) > 2 && (input[1] == '[' || input[1] == 'O'):
			size = 2
			for size < len(input) && (input[size] < 0x40 || input[size] > 0x7e) {
				size++
			}
			if size < len(input) {
				if name, ok := escapes[input[size]]; ok && size == 2 {
					list = append(list, name)
				}
				size++
			}
		case b == 0x1b:
			list = append(list, "esc")
		case b == '\r':
			list = append(list, "enter")
		case b == '\t':
			list = append(list, "tab")
		case b == 0x7f || b == 0x08:
			list = append(list, "backspace")
		case b == ' ':
			list = append(list, "space")
		case b >= 0x01 && b <= 0x1a:
			list = append(list, "ctrl-"+string(rune('a'+b-1)))
		case b < 0x20:
		default:
			var r rune
			r, size = utf8.DecodeRune(input)
			list = append(list, string(r))
		}
		input = input[size:]
	}
	return list
}

func (p *picker) press(key string) bool {
	if !p.fetching {
		p.notice = ""
	}
	if p.filtering {
		return p.typeFilter(key)
	}
	pending := p.pending
	p.pending = ""
	if action, ok := p.keymap[key+key]; ok && utf8.RuneCountInString(key) == 1 {
		if pending == key {
			return p.act(action)
		}
		p.pending = key
	}
	return p.act(p.keymap.action(key))
}

func (p *picker) typeFilter(key string) bool {
	switch key {
	case "esc":
		p.filtering = false
		p.filter = ""
	case "enter":
		return p.act("select")
	case "up", "down", "ctrl-c":
		return p.act(builtinKeys[key])
	case "backspace":
		if p.filter != "" {
			_, size := utf8.DecodeLastRuneInString(p.filter)
			p.filter = p.filter[:len(p.filter)-size]
		}
	case "space":
		p.filter += " "
	default:
		if utf8.RuneCountInString(key) != 1 {
			return p.act(p.keymap[key])
		}
		p.filter += key
	}
	p.rebuild(p.identity())
	return false
}

func (p *picker) act(action string) bool {
	last := max(len(p.rows)-1, 0)
	switch action {
	case "quit":
		return true
	case "down":
		p.cursor = min(p.cursor+1, last)
	case "up":
		p.cursor = max(p.cursor-1, 0)
	case "first":
		p.cursor = 0
	case "last":
		p.cursor = last
	case "next_session":
		for i := p.cursor + 1; i < len(p.rows); i++ {
			if p.rows[i].kind == sessionRow {
				p.cursor = i
				break
			}
		}
	case "prev_session":
		for i := p.cursor - 1; i >= 0; i-- {
			if p.rows[i].kind == sessionRow {
				p.cursor = i
				break
			}
		}
	case "toggle":
		if p.cursor < len(p.rows) {
			fold := p.rows[p.cursor].fold
			p.collapsed[fold] = !p.collapsed[fold]
			p.rebuild(fold)
		}
	case "open_all":
		identity := p.identity()
		p.collapsed = map[string]bool{}
		p.rebuild(identity)
	case "close_all":
		identity := ""
		if p.cursor < len(p.rows) {
			identity = p.rows[p.cursor].session
		}
		for _, s := range p.sessions {
			p.collapsed[s.ID] = true
			for _, tab := range s.Tabs {
				p.collapsed[tab.ID] = true
			}
		}
		p.rebuild(identity)
	case "select":
		if p.cursor >= len(p.rows) {
			return false
		}
		if err := p.rex.Jump(p.rows[p.cursor].target, p.clientID); err != nil {
			p.notice = "Error: " + err.Error()
			return false
		}
		return true
	case "filter":
		p.filtering = true
	case "refresh":
		p.refresh()
	case "help":
		p.help = !p.help
	}
	return false
}

func (p *picker) status() []string {
	switch {
	case p.notice != "":
		return []string{p.notice}
	case p.filtering:
		return []string{"/ " + p.filter + "▏"}
	}
	drawer := p.keymap.drawer()
	main := p.keymap.line(mainHints)
	help := p.keymap.line([]hint{helpHint})
	if help == "" {
		return append([]string{main}, drawer...)
	}
	footer := main
	if len(drawer) > 0 {
		footer = p.keymap.line(append(slices.Clone(mainHints), helpHint))
	}
	if textWidth(footer) > p.size.Columns {
		footer = help
		if main != "" {
			drawer = append([]string{main}, drawer...)
		}
	}
	if p.help {
		return append(wrap(drawer, p.size.Columns), footer)
	}
	return []string{footer}
}

func (p *picker) frame() string {
	status := p.status()
	if keep := max(p.size.Rows-1, 1); len(status) > keep {
		status = status[len(status)-keep:]
	}
	columns, height := max(p.size.Columns, 1), max(p.size.Rows-len(status), 1)
	if p.cursor < p.top {
		p.top = p.cursor
	}
	if p.cursor >= p.top+height {
		p.top = p.cursor - height + 1
	}
	var b strings.Builder
	b.WriteString("\x1b[H")
	for i := 0; i < height; i++ {
		index := p.top + i
		if index < len(p.rows) {
			b.WriteString(render(p.rows[index], columns, index == p.cursor))
		} else if i == 0 && p.notice == "" && !p.fetching {
			b.WriteString("No panes.")
		}
		b.WriteString("\x1b[K\r\n")
	}
	for i, line := range status {
		if i > 0 {
			b.WriteString("\r\n")
		}
		b.WriteString("\x1b[2m" + fit(printable(line), columns) + "\x1b[0m\x1b[K")
	}
	return b.String()
}
