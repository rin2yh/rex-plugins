package main

import (
	"fmt"
	"strings"
	"unicode/utf8"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

const footer = "enter jump · l/h session · / filter · q quit · ? help"

var helpLines = []string{
	"j/k move · gg/G top/bottom · space fold",
	"R/M unfold/fold all · r refresh",
}

var defaultKeys = map[string]string{
	"j":      "down",
	"k":      "up",
	"down":   "down",
	"up":     "up",
	"gg":     "first",
	"G":      "last",
	"l":      "next_session",
	"h":      "prev_session",
	"space":  "toggle",
	"R":      "open_all",
	"M":      "close_all",
	"enter":  "select",
	"/":      "filter",
	"q":      "quit",
	"ctrl-c": "quit",
	"r":      "refresh",
	"?":      "help",
}

type picker struct {
	rex       Rex
	clientID  string
	keymap    map[string]string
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

func newPicker(rex Rex, clientID string) blockplugin.UI {
	return func(t *blockplugin.Terminal) error {
		p := &picker{rex: rex, clientID: clientID, keymap: defaultKeys, collapsed: map[string]bool{}, size: t.Size, loaded: make(chan result, 1)}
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

func keys(input []byte) []string {
	var list []string
	for len(input) > 0 {
		switch b := input[0]; {
		case b == 0x1b && len(input) > 2 && (input[1] == '[' || input[1] == 'O'):
			end := 2
			for end < len(input) && (input[end] < 0x40 || input[end] > 0x7e) {
				end++
			}
			if end < len(input) {
				switch input[end] {
				case 'A':
					list = append(list, "up")
				case 'B':
					list = append(list, "down")
				}
				end++
			}
			input = input[end:]
		case b == 0x1b:
			list = append(list, "esc")
			input = input[1:]
		case b == '\r' || b == '\n':
			list = append(list, "enter")
			input = input[1:]
		case b == 0x7f || b == 0x08:
			list = append(list, "backspace")
			input = input[1:]
		case b == 0x03:
			list = append(list, "ctrl-c")
			input = input[1:]
		case b == ' ':
			list = append(list, "space")
			input = input[1:]
		case b < 0x20:
			input = input[1:]
		default:
			r, size := utf8.DecodeRune(input)
			list = append(list, string(r))
			input = input[size:]
		}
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
	if action, ok := p.keymap[key+key]; ok {
		if pending == key {
			return p.act(action)
		}
		p.pending = key
		if _, single := p.keymap[key]; !single {
			return false
		}
	}
	return p.act(p.keymap[key])
}

func (p *picker) typeFilter(key string) bool {
	switch key {
	case "esc":
		p.filtering = false
		p.filter = ""
	case "enter":
		return p.act("select")
	case "up", "down":
		return p.act(key)
	case "ctrl-c":
		return true
	case "backspace":
		if p.filter != "" {
			_, size := utf8.DecodeLastRuneInString(p.filter)
			p.filter = p.filter[:len(p.filter)-size]
		}
	case "space":
		p.filter += " "
	default:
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
	var lines []string
	if p.help && !p.filtering {
		lines = append(lines, helpLines...)
	}
	switch {
	case p.notice != "":
		lines = append(lines, p.notice)
	case p.filtering:
		lines = append(lines, "/ "+p.filter+"▏")
	default:
		lines = append(lines, footer)
	}
	return lines
}

func (p *picker) frame() string {
	status := p.status()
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
		b.WriteString("\x1b[2m" + fit(line, columns) + "\x1b[0m\x1b[K")
	}
	return b.String()
}
