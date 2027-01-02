package blockplugin

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"strconv"
	"strings"
)

const Revision = 77

const maxLine = 8 << 20

type Plugin struct {
	Version string
}

type message struct {
	Type           string `json:"type"`
	ID             int    `json:"id,omitempty"`
	APIRevision    int    `json:"api_revision,omitempty"`
	APIMinRevision int    `json:"api_min_revision,omitempty"`
}

type welcome struct {
	Type        string   `json:"type"`
	APIRevision int      `json:"api_revision"`
	Version     string   `json:"version"`
	Creators    []string `json:"creators"`
}

type reply struct {
	Type string `json:"type"`
	ID   int    `json:"id"`
}

type bye struct {
	Type   string `json:"type"`
	Reason string `json:"reason"`
}

var ErrRefused = errors.New("the plugin refused to start")

func (p Plugin) Serve(in io.Reader, out io.Writer) error {
	lines := bufio.NewScanner(in)
	lines.Buffer(make([]byte, 0, 64<<10), maxLine)
	enc := json.NewEncoder(out)
	for lines.Scan() {
		var m message
		if err := json.Unmarshal(lines.Bytes(), &m); err != nil {
			continue
		}
		switch m.Type {
		case "hello":
			if m.APIMinRevision > Revision {
				reason := fmt.Sprintf("Rex needs API revision %d or newer and this plugin speaks %d, so update the plugin", m.APIMinRevision, Revision)
				if err := enc.Encode(bye{Type: "bye", Reason: reason}); err != nil {
					return err
				}
				return fmt.Errorf("%w: %s", ErrRefused, reason)
			}
			if err := enc.Encode(welcome{Type: "welcome", APIRevision: min(m.APIRevision, Revision), Version: p.Version, Creators: []string{}}); err != nil {
				return err
			}
		case "ping":
			if err := enc.Encode(reply{Type: "reply", ID: m.ID}); err != nil {
				return err
			}
		case "shutdown":
			return enc.Encode(bye{Type: "bye", Reason: "shutdown"})
		}
	}
	if err := lines.Err(); err != nil {
		return err
	}
	return io.ErrUnexpectedEOF
}

func Pipes(value string) (*os.File, *os.File, error) {
	in, out, ok := strings.Cut(value, ",")
	if !ok {
		return nil, nil, fmt.Errorf("REX_PLUGIN_PIPES is %q, not two file descriptors", value)
	}
	r, err := strconv.ParseUint(in, 10, 31)
	if err != nil {
		return nil, nil, fmt.Errorf("REX_PLUGIN_PIPES is %q, not two file descriptors", value)
	}
	w, err := strconv.ParseUint(out, 10, 31)
	if err != nil {
		return nil, nil, fmt.Errorf("REX_PLUGIN_PIPES is %q, not two file descriptors", value)
	}
	return os.NewFile(uintptr(r), "rex-plugin-in"), os.NewFile(uintptr(w), "rex-plugin-out"), nil
}
