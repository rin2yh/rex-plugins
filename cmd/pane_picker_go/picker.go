package main

import (
	"fmt"
	"strings"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

const footer = "j/k move · r refresh · q quit"

type row struct {
	text   string
	header bool
}

type picker struct {
	source   Source
	rows     []row
	cursor   int
	top      int
	size     blockplugin.Size
	notice   string
	loaded   chan result
	fetching bool
}

type result struct {
	sessions []Session
	err      error
}

func newPicker(source Source) blockplugin.UI {
	return func(t *blockplugin.Terminal) error {
		p := &picker{source: source, size: t.Size, loaded: make(chan result, 1)}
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
			if p.keys(event.Input) {
				return nil
			}
		case r := <-p.loaded:
			p.fetching = false
			p.show(r)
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
		sessions, err := p.source.Sessions()
		p.loaded <- result{sessions, err}
	}()
}

func (p *picker) show(r result) {
	p.notice = ""
	if r.err != nil {
		p.notice = "Error: " + r.err.Error()
		return
	}
	p.rows = rows(r.sessions)
	if len(p.rows) == 0 {
		p.notice = "No panes."
	}
	p.cursor = min(p.cursor, max(len(p.rows)-1, 0))
}

func (p *picker) keys(input []byte) bool {
	text := strings.NewReplacer("\x1b[A", "k", "\x1b[B", "j", "\x1bOA", "k", "\x1bOB", "j").Replace(string(input))
	for _, key := range text {
		switch key {
		case 'q', 3:
			return true
		case 'j':
			p.cursor = min(p.cursor+1, max(len(p.rows)-1, 0))
		case 'k':
			p.cursor = max(p.cursor-1, 0)
		case 'r':
			p.refresh()
		}
	}
	return false
}

func rows(sessions []Session) []row {
	list := []row{}
	for _, s := range sessions {
		list = append(list, row{text: "▾ " + s.Label, header: true})
		for _, tab := range s.Tabs {
			list = append(list, row{text: "  ▾ " + tab.Label, header: true})
			for _, pane := range tab.Panes {
				mark := " "
				if pane.Focused {
					mark = "*"
				}
				text := "    " + mark + " " + pane.Title
				if pane.State != "" {
					text += " [" + pane.State + "]"
				}
				if pane.Detail != "" {
					text += "  " + pane.Detail
				}
				list = append(list, row{text: text})
			}
		}
	}
	return list
}

func (p *picker) frame() string {
	columns, height := max(p.size.Columns, 1), max(p.size.Rows-1, 1)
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
		switch {
		case p.notice != "" && i == 0 && len(p.rows) == 0:
			b.WriteString(fit(p.notice, columns))
		case index < len(p.rows):
			line := fit(p.rows[index].text, columns)
			switch {
			case index == p.cursor:
				b.WriteString("\x1b[7m" + line + "\x1b[0m")
			case p.rows[index].header:
				b.WriteString("\x1b[1m" + line + "\x1b[0m")
			default:
				b.WriteString(line)
			}
		}
		b.WriteString("\x1b[K\r\n")
	}
	status := footer
	if p.notice != "" && len(p.rows) > 0 {
		status = p.notice
	}
	b.WriteString("\x1b[2m" + fit(status, columns) + "\x1b[0m\x1b[K")
	return b.String()
}

func fit(text string, columns int) string {
	width := 0
	for i, r := range text {
		w := runeWidth(r)
		if width+w > columns {
			return text[:i]
		}
		width += w
	}
	return text
}

func runeWidth(r rune) int {
	switch {
	case r < 0x20, r >= 0x7f && r < 0xa0:
		return 0
	case r >= 0x300 && r <= 0x36f, r >= 0x200b && r <= 0x200f, r >= 0xfe00 && r <= 0xfe0f:
		return 0
	case r >= 0x1100 && r <= 0x115f, r >= 0x2e80 && r <= 0xa4cf, r >= 0xac00 && r <= 0xd7a3,
		r >= 0xf900 && r <= 0xfaff, r >= 0xfe30 && r <= 0xfe4f, r >= 0xff00 && r <= 0xff60,
		r >= 0xffe0 && r <= 0xffe6, r >= 0x1f300 && r <= 0x1faff, r >= 0x20000 && r <= 0x3fffd:
		return 2
	}
	return 1
}
