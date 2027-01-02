package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
)

const terminalCreator = "com.superlogical.terminal"

type Session struct {
	ID    string
	Label string
	Tabs  []Tab
}

type Tab struct {
	ID    string
	Label string
	Panes []Pane
}

var defaultLabel = regexp.MustCompile(`^Window [0-9a-f]+$`)

func (t Tab) focused() Pane {
	for _, pane := range t.Panes {
		if pane.Focused {
			return pane
		}
	}
	return t.Panes[0]
}

func (t Tab) name() string {
	if t.Label == "" || defaultLabel.MatchString(t.Label) {
		return t.focused().Title
	}
	return t.Label
}

type Pane struct {
	ID      string
	Title   string
	Detail  string
	State   string
	Focused bool
}

type Target struct {
	SessionID string
	WindowID  string
	BlockID   string
}

type Rex interface {
	Sessions() ([]Session, error)
	Jump(target Target, clientID string) error
}

type runner func(args ...string) ([]byte, error)

type rexSource struct {
	run     runner
	exclude string
}

func rexCLI() runner {
	bin := "rex"
	if dir := os.Getenv("REX_BIN_DIR"); dir != "" {
		bin = filepath.Join(dir, "rex")
	}
	return func(args ...string) ([]byte, error) {
		out, err := exec.Command(bin, args...).Output()
		if err != nil {
			var exit *exec.ExitError
			if errors.As(err, &exit) && len(exit.Stderr) > 0 {
				return nil, errors.New(strings.TrimPrefix(strings.TrimSpace(string(exit.Stderr)), "Error: "))
			}
			return nil, err
		}
		return out, nil
	}
}

func (s rexSource) call(method string, args, result any) error {
	encoded, err := json.Marshal(args)
	if err != nil {
		return err
	}
	out, err := s.run("api", "call", method, string(encoded))
	if err != nil {
		return fmt.Errorf("%s: %w", method, err)
	}
	if result == nil {
		return nil
	}
	return json.Unmarshal(out, result)
}

func (s rexSource) Jump(target Target, clientID string) error {
	focus := map[string]string{"session_id": target.SessionID, "block_id": target.BlockID}
	if err := s.call("session.focus_block", focus, nil); err != nil {
		return err
	}
	if clientID == "" {
		return nil
	}
	_, err := s.run("-C", clientID, "do", "session.select", "session_id="+target.SessionID, "window_id="+target.WindowID)
	return err
}

type sessionList struct {
	Sessions []struct {
		SessionID string `json:"session_id"`
		Label     string `json:"label"`
	} `json:"sessions"`
}

type sessionView struct {
	Windows []struct {
		WindowID       string `json:"window_id"`
		Label          string `json:"label"`
		FocusedBlockID string `json:"focused_block_id"`
		Layers         []struct {
			Blocks []viewBlock `json:"blocks"`
		} `json:"layers"`
	} `json:"windows"`
}

type viewBlock struct {
	BlockID     string `json:"block_id"`
	Label       string `json:"label"`
	CreatorName string `json:"creator_name"`
}

type programStatus struct {
	Records []struct {
		State string `json:"state"`
		Msg   string `json:"msg"`
	} `json:"records"`
}

type blockTitle struct {
	Title string `json:"title"`
}

type process struct {
	Home       string    `json:"home"`
	Foreground *program  `json:"foreground"`
	Ancestors  []program `json:"ancestors"`
}

type program struct {
	Name string `json:"name"`
	Cwd  string `json:"cwd"`
}

func (s rexSource) Sessions() ([]Session, error) {
	var list sessionList
	if err := s.call("session.list", struct{}{}, &list); err != nil {
		return nil, err
	}
	sessions := []Session{}
	for _, item := range list.Sessions {
		var view sessionView
		if err := s.call("session.view", map[string]string{"session_id": item.SessionID}, &view); err != nil {
			return nil, err
		}
		session := Session{ID: item.SessionID, Label: item.Label}
		for _, w := range view.Windows {
			tab := Tab{ID: w.WindowID, Label: w.Label}
			for _, layer := range w.Layers {
				for _, b := range layer.Blocks {
					if b.CreatorName == s.exclude {
						continue
					}
					pane := s.describe(item.SessionID, b)
					pane.Focused = b.BlockID == w.FocusedBlockID
					tab.Panes = append(tab.Panes, pane)
				}
			}
			if len(tab.Panes) > 0 {
				session.Tabs = append(session.Tabs, tab)
			}
		}
		if len(session.Tabs) > 0 {
			sessions = append(sessions, session)
		}
	}
	return sessions, nil
}

func (s rexSource) method(sessionID, blockID, method string, result any) bool {
	args := map[string]any{"session_id": sessionID, "block_id": blockID, "method": method, "args": struct{}{}}
	return s.call("block.method", args, result) == nil
}

func (s rexSource) describe(sessionID string, b viewBlock) Pane {
	pane := Pane{ID: b.BlockID, Title: b.Label}
	if b.CreatorName != terminalCreator {
		return pane
	}
	var status programStatus
	if s.method(sessionID, b.BlockID, "program_status", &status) && len(status.Records) > 0 {
		pane.State = status.Records[0].State
		pane.Detail = status.Records[0].Msg
	}
	var title blockTitle
	s.method(sessionID, b.BlockID, "title", &title)
	if title.Title != "" && pane.Detail != "" {
		pane.Title = title.Title
		return pane
	}
	var p process
	var fg *program
	if s.method(sessionID, b.BlockID, "process", &p) {
		fg = p.Foreground
		if fg == nil && len(p.Ancestors) > 0 {
			fg = &p.Ancestors[0]
		}
	}
	if fg != nil && fg.Cwd != "" && pane.Detail == "" {
		pane.Detail = fg.Cwd
		if p.Home != "" && strings.HasPrefix(fg.Cwd, p.Home) {
			pane.Detail = "~" + strings.TrimPrefix(fg.Cwd, p.Home)
		}
	}
	if title.Title != "" {
		pane.Title = title.Title
	} else if fg != nil && fg.Name != "" {
		pane.Title = fg.Name
	}
	return pane
}
