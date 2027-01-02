package blockplugin

import (
	"encoding/binary"
	"io"
	"net"
	"sync/atomic"
)

const (
	frameInput  = 1
	frameResize = 2
)

const maxFrame = 1 << 20

type Size struct {
	Columns    int `json:"columns"`
	Rows       int `json:"rows"`
	CellWidth  int `json:"cell_width"`
	CellHeight int `json:"cell_height"`
}

type Event struct {
	Input  []byte
	Resize *Size
}

type Terminal struct {
	Size    Size
	Events  <-chan Event
	conn    net.Conn
	done    chan struct{}
	written atomic.Int64
}

func newTerminal(conn net.Conn, size Size) *Terminal {
	events := make(chan Event)
	t := &Terminal{Size: size, Events: events, conn: conn, done: make(chan struct{})}
	go func() {
		defer close(events)
		for {
			event, ok, err := readFrame(conn)
			if err != nil {
				return
			}
			if !ok {
				continue
			}
			select {
			case events <- event:
			case <-t.done:
				return
			}
		}
	}()
	return t
}

func (t *Terminal) Write(p []byte) (int, error) {
	n, err := t.conn.Write(p)
	t.written.Add(int64(n))
	return n, err
}

func readFrame(r io.Reader) (Event, bool, error) {
	var head [5]byte
	if _, err := io.ReadFull(r, head[:]); err != nil {
		return Event{}, false, err
	}
	length := binary.BigEndian.Uint32(head[1:])
	if length > maxFrame {
		return Event{}, false, io.ErrUnexpectedEOF
	}
	payload := make([]byte, length)
	if _, err := io.ReadFull(r, payload); err != nil {
		return Event{}, false, err
	}
	switch head[0] {
	case frameInput:
		return Event{Input: payload}, true, nil
	case frameResize:
		if length != 16 {
			return Event{}, false, nil
		}
		return Event{Resize: &Size{
			Columns:    int(binary.BigEndian.Uint32(payload[0:])),
			Rows:       int(binary.BigEndian.Uint32(payload[4:])),
			CellWidth:  int(binary.BigEndian.Uint32(payload[8:])),
			CellHeight: int(binary.BigEndian.Uint32(payload[12:])),
		}}, true, nil
	}
	return Event{}, false, nil
}
