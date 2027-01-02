package blockplugin

import (
	"bufio"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"os"
	"strconv"
	"strings"
	"sync"
)

const Revision = 77

const maxLine = 8 << 20

var ErrRefused = errors.New("the plugin refused to start")

var ErrStopped = errors.New("Rex closed the terminal")

type Plugin struct {
	Version  string
	Creators []Creator
}

type Creator struct {
	Name        string
	Title       string
	Description string
	Flavors     []Flavor
	Open        func(Block) (UI, error)
}

type Flavor struct {
	Name        string   `json:"name"`
	Title       string   `json:"title"`
	Description string   `json:"description"`
	UI          []string `json:"ui"`
}

type Block struct {
	ID        string
	SessionID string
	Flavor    string
	ClientID  string
	Options   json.RawMessage
	Settings  json.RawMessage
}

type UI func(*Terminal) error

type message struct {
	Type           string          `json:"type"`
	ID             int             `json:"id"`
	APIRevision    int             `json:"api_revision"`
	APIMinRevision int             `json:"api_min_revision"`
	DataEndpoint   string          `json:"data_endpoint"`
	SessionID      string          `json:"session_id"`
	BlockID        string          `json:"block_id"`
	Creator        string          `json:"creator"`
	Flavor         string          `json:"flavor"`
	Seq            int             `json:"seq"`
	StreamID       int             `json:"stream_id"`
	Token          string          `json:"token"`
	Size           Size            `json:"size"`
	Options        json.RawMessage `json:"options"`
	Settings       json.RawMessage `json:"settings"`
	Caller         struct {
		ClientID string `json:"client_id"`
	} `json:"caller"`
}

type welcome struct {
	Type        string           `json:"type"`
	APIRevision int              `json:"api_revision"`
	Version     string           `json:"version"`
	Creators    []welcomeCreator `json:"creators"`
}

type welcomeCreator struct {
	Name        string     `json:"name"`
	Title       string     `json:"title"`
	Description string     `json:"description"`
	Flavors     []Flavor   `json:"flavors"`
	API         welcomeAPI `json:"api"`
}

type welcomeAPI struct {
	Events  struct{} `json:"events"`
	Methods struct{} `json:"methods"`
}

type reply struct {
	Type  string      `json:"type"`
	ID    int         `json:"id"`
	Error *replyError `json:"error,omitempty"`
}

type replyError struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

type ack struct {
	Type    string `json:"type"`
	BlockID string `json:"block_id"`
	Seq     int    `json:"seq"`
}

type dataClosed struct {
	Type           string `json:"type"`
	BlockID        string `json:"block_id"`
	StreamID       int    `json:"stream_id"`
	Code           int    `json:"code"`
	Count          int64  `json:"count"`
	Message        string `json:"message"`
	TerminalResult string `json:"terminal_result"`
}

type bye struct {
	Type   string `json:"type"`
	Reason string `json:"reason"`
}

type stream struct {
	block string
	id    int
}

type session struct {
	plugin   Plugin
	mu       sync.Mutex
	enc      *json.Encoder
	endpoint string
	settings json.RawMessage
	blocks   map[string]UI
	streams  map[stream]net.Conn
	running  sync.WaitGroup
}

func (p Plugin) Serve(in io.Reader, out io.Writer) error {
	s := &session{plugin: p, enc: json.NewEncoder(out), blocks: map[string]UI{}, streams: map[stream]net.Conn{}}
	lines := bufio.NewScanner(in)
	lines.Buffer(make([]byte, 0, 64<<10), maxLine)
	for lines.Scan() {
		var m message
		if err := json.Unmarshal(lines.Bytes(), &m); err != nil {
			continue
		}
		done, err := s.handle(m)
		if done || err != nil {
			return err
		}
	}
	s.closeStreams()
	if err := lines.Err(); err != nil {
		return err
	}
	return io.ErrUnexpectedEOF
}

func (s *session) send(v any) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.enc.Encode(v)
}

func (s *session) fail(id int, code, text string) error {
	return s.send(reply{Type: "reply", ID: id, Error: &replyError{Code: code, Message: text}})
}

func (s *session) handle(m message) (bool, error) {
	switch m.Type {
	case "hello":
		if m.APIMinRevision > Revision {
			reason := fmt.Sprintf("Rex needs API revision %d or newer and this plugin speaks %d, so update the plugin", m.APIMinRevision, Revision)
			if err := s.send(bye{Type: "bye", Reason: reason}); err != nil {
				return true, err
			}
			return true, fmt.Errorf("%w: %s", ErrRefused, reason)
		}
		s.endpoint = m.DataEndpoint
		s.settings = m.Settings
		return false, s.send(welcome{Type: "welcome", APIRevision: min(m.APIRevision, Revision), Version: s.plugin.Version, Creators: s.creators()})
	case "block.create", "block.restore":
		return false, s.create(m)
	case "block.close":
		s.mu.Lock()
		delete(s.blocks, m.BlockID)
		for key, conn := range s.streams {
			if key.block == m.BlockID {
				conn.Close()
			}
		}
		s.mu.Unlock()
		return false, s.send(reply{Type: "reply", ID: m.ID})
	case "block.event":
		return false, s.send(ack{Type: "ack", BlockID: m.BlockID, Seq: m.Seq})
	case "terminal.open":
		return false, s.open(m)
	case "data.cancel":
		s.mu.Lock()
		conn := s.streams[stream{m.BlockID, m.StreamID}]
		s.mu.Unlock()
		if conn != nil {
			conn.Close()
		}
		return false, nil
	case "ping", "block.snapshot":
		return false, s.send(reply{Type: "reply", ID: m.ID})
	case "block.call":
		return false, s.fail(m.ID, "not_found", "the block has no methods")
	case "shutdown":
		s.closeStreams()
		return true, s.send(bye{Type: "bye", Reason: "shutdown"})
	}
	return false, nil
}

func (s *session) creators() []welcomeCreator {
	list := []welcomeCreator{}
	for _, c := range s.plugin.Creators {
		list = append(list, welcomeCreator{Name: c.Name, Title: c.Title, Description: c.Description, Flavors: c.Flavors})
	}
	return list
}

func (s *session) create(m message) error {
	for _, c := range s.plugin.Creators {
		if c.Name != m.Creator {
			continue
		}
		ui, err := c.Open(Block{ID: m.BlockID, SessionID: m.SessionID, Flavor: m.Flavor, ClientID: m.Caller.ClientID, Options: m.Options, Settings: s.settings})
		if err != nil {
			return s.fail(m.ID, "internal", err.Error())
		}
		s.mu.Lock()
		s.blocks[m.BlockID] = ui
		s.mu.Unlock()
		return s.send(reply{Type: "reply", ID: m.ID})
	}
	return s.fail(m.ID, "not_found", fmt.Sprintf("the plugin offers no creator %q", m.Creator))
}

func (s *session) open(m message) error {
	s.mu.Lock()
	ui := s.blocks[m.BlockID]
	s.mu.Unlock()
	if ui == nil {
		return s.fail(m.ID, "not_found", "the plugin does not know the block")
	}
	token, err := base64.RawURLEncoding.DecodeString(m.Token)
	if err != nil {
		return s.fail(m.ID, "invalid_input", "the token is not base64url")
	}
	if err := s.send(reply{Type: "reply", ID: m.ID}); err != nil {
		return err
	}
	conn, err := net.Dial("unix", s.endpoint)
	if err != nil {
		return s.send(dataClosed{Type: "data.closed", BlockID: m.BlockID, StreamID: m.StreamID, Code: 1, Message: err.Error(), TerminalResult: "failed"})
	}
	if _, err := conn.Write(append([]byte{1}, token...)); err != nil {
		conn.Close()
		return s.send(dataClosed{Type: "data.closed", BlockID: m.BlockID, StreamID: m.StreamID, Code: 1, Message: err.Error(), TerminalResult: "failed"})
	}
	key := stream{m.BlockID, m.StreamID}
	s.mu.Lock()
	s.streams[key] = conn
	s.mu.Unlock()
	s.running.Add(1)
	go func() {
		defer s.running.Done()
		t := newTerminal(conn, m.Size)
		err := ui(t)
		close(t.done)
		conn.Close()
		s.mu.Lock()
		delete(s.streams, key)
		s.mu.Unlock()
		closed := dataClosed{Type: "data.closed", BlockID: m.BlockID, StreamID: m.StreamID, Count: t.written.Load(), TerminalResult: "done"}
		if errors.Is(err, ErrStopped) {
			closed.Code, closed.Message, closed.TerminalResult = 7, "EOF", "stopped"
		} else if err != nil {
			closed.Code, closed.Message, closed.TerminalResult = 1, err.Error(), "failed"
		}
		s.send(closed)
	}()
	return nil
}

func (s *session) closeStreams() {
	s.mu.Lock()
	for _, conn := range s.streams {
		conn.Close()
	}
	s.mu.Unlock()
	s.running.Wait()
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
