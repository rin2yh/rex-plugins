package main

import (
	"fmt"
	"strings"
)

type kind int

const (
	sessionRow kind = iota
	tabRow
	paneRow
)

type span struct {
	text  string
	style string
}

type row struct {
	kind    kind
	target  Target
	fold    string
	session string
	spans   []span
}

func (r row) identity() string {
	if r.kind == paneRow {
		return r.target.BlockID
	}
	return r.fold
}

func (r row) plain() string {
	var b strings.Builder
	for _, s := range r.spans {
		b.WriteString(s.text)
	}
	return b.String()
}

func header(indent, label, count, style string, folded bool) []span {
	if folded {
		return []span{{indent + "▸ " + label, style}, {" (" + count + ")", "2"}}
	}
	return []span{{indent + "▾ " + label, style}}
}

func matches(s Session, tab Tab, pane Pane, filter string) bool {
	if filter == "" {
		return true
	}
	text := strings.ToLower(strings.Join([]string{s.Label, tab.name(), pane.Title, pane.State, pane.Detail}, " "))
	for _, word := range strings.Fields(strings.ToLower(filter)) {
		if !strings.Contains(text, word) {
			return false
		}
	}
	return true
}

func rows(sessions []Session, collapsed map[string]bool, filter string) []row {
	list := []row{}
	for _, s := range sessions {
		var body []row
		tabs := 0
		var first Target
		for index, tab := range s.Tabs {
			var panes []row
			for _, pane := range tab.Panes {
				if !matches(s, tab, pane, filter) {
					continue
				}
				spans := []span{{"      • " + pane.Title, ""}}
				if pane.State != "" {
					style := "32"
					if pane.State == "working" {
						style = "33"
					}
					spans = []span{{"      ★ " + pane.Title + " ", ""}, {pane.State, style}}
				}
				if pane.Detail != "" {
					spans = append(spans, span{" " + pane.Detail, "2"})
				}
				panes = append(panes, row{kind: paneRow, target: Target{s.ID, tab.ID, pane.ID}, fold: tab.ID, session: s.ID, spans: spans})
			}
			if len(panes) == 0 {
				continue
			}
			tabs++
			target := Target{s.ID, tab.ID, tab.focused().ID}
			if tabs == 1 {
				first = target
			}
			folded := collapsed[tab.ID] && filter == ""
			label := fmt.Sprintf("%d. %s", index+1, tab.name())
			body = append(body, row{kind: tabRow, target: target, fold: tab.ID, session: s.ID,
				spans: header("  ", label, fmt.Sprintf("%d panes", len(tab.Panes)), "1;34", folded)})
			if !folded {
				body = append(body, panes...)
			}
		}
		if tabs == 0 {
			continue
		}
		folded := collapsed[s.ID] && filter == ""
		label := "■ " + s.Label
		list = append(list, row{kind: sessionRow, target: first, fold: s.ID, session: s.ID,
			spans: header("", label, fmt.Sprintf("%d tabs", tabs), "1;35", folded)})
		if !folded {
			list = append(list, body...)
		}
	}
	return list
}

func render(r row, columns int, selected bool) string {
	var b strings.Builder
	if selected {
		b.WriteString("\x1b[7m")
	}
	width := 0
	for _, s := range r.spans {
		whole := printable(s.text)
		text := fit(whole, columns-width)
		if text == "" {
			break
		}
		width += textWidth(text)
		if s.style != "" && !selected {
			b.WriteString("\x1b[" + s.style + "m" + text + "\x1b[0m")
		} else {
			b.WriteString(text)
		}
		if text != whole {
			break
		}
	}
	if selected {
		b.WriteString("\x1b[0m")
	}
	return b.String()
}

func printable(text string) string {
	return strings.Map(func(r rune) rune {
		if r < 0x20 || r >= 0x7f && r < 0xa0 {
			return ' '
		}
		return r
	}, text)
}

func wrap(lines []string, columns int) []string {
	var out []string
	for _, line := range lines {
		if textWidth(line) <= columns {
			out = append(out, line)
			continue
		}
		current := ""
		for _, hint := range strings.Split(line, " | ") {
			if current != "" && textWidth(current+" | "+hint) <= columns {
				current += " | " + hint
				continue
			}
			if current != "" {
				out = append(out, current)
			}
			current = hint
		}
		out = append(out, current)
	}
	return out
}

func textWidth(text string) int {
	width := 0
	for _, r := range text {
		width += runeWidth(r)
	}
	return width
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
