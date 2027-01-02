package blockplugin

import (
	"bufio"
	"bytes"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"path/filepath"
	"testing"
)

func TestReadFrame(t *testing.T) {
	recorded := "030000000100" +
		"04000000027b7d" +
		"01000000016a" +
		"020000001000000064" + "0000001e" + "00000008" + "00000010" +
		"0200000001ff"
	data, err := hex.DecodeString(recorded)
	if err != nil {
		t.Fatal(err)
	}
	r := bytes.NewReader(data)
	var got []Event
	for {
		event, ok, err := readFrame(r)
		if err != nil {
			break
		}
		if ok {
			got = append(got, event)
		}
	}
	if len(got) != 2 {
		t.Fatalf("readFrame gave %d events, want the input and the resize", len(got))
	}
	if string(got[0].Input) != "j" {
		t.Errorf("input is %q, want j", got[0].Input)
	}
	want := Size{Columns: 100, Rows: 30, CellWidth: 8, CellHeight: 16}
	if got[1].Resize == nil || *got[1].Resize != want {
		t.Errorf("resize is %+v, want %+v", got[1].Resize, want)
	}
}

func TestServeRunsTheTerminalUIOverTheDataSocket(t *testing.T) {
	endpoint := filepath.Join(t.TempDir(), "0.sock")
	listener, err := net.Listen("unix", endpoint)
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()

	plugin := Plugin{Version: "v1.2.3", Creators: []Creator{{
		Name:        "com.example.echo",
		Title:       "Echo",
		Description: "Echoes keys.",
		Flavors:     []Flavor{{Name: "echo", Title: "Echo", Description: "Echoes keys.", UI: []string{"terminal"}}},
		Open: func(Block) (UI, error) {
			return func(term *Terminal) error {
				for event := range term.Events {
					if string(event.Input) == "q" {
						return nil
					}
					fmt.Fprintf(term, "got %s", event.Input)
				}
				return ErrStopped
			}, nil
		},
	}}}

	toPlugin, hostIn := io.Pipe()
	hostOut, fromPlugin := io.Pipe()
	served := make(chan error, 1)
	go func() { served <- plugin.Serve(toPlugin, fromPlugin) }()
	lines := bufio.NewScanner(hostOut)
	say := func(line string) {
		t.Helper()
		if _, err := io.WriteString(hostIn, line+"\n"); err != nil {
			t.Fatal(err)
		}
	}
	hear := func() map[string]any {
		t.Helper()
		if !lines.Scan() {
			t.Fatalf("the plugin wrote nothing: %v", lines.Err())
		}
		var m map[string]any
		if err := json.Unmarshal(lines.Bytes(), &m); err != nil {
			t.Fatal(err)
		}
		return m
	}

	say(`{"type":"hello","api_revision":77,"api_min_revision":72,"data_endpoint":"` + endpoint + `"}`)
	creators := hear()["creators"].([]any)
	if name := creators[0].(map[string]any)["name"]; name != "com.example.echo" {
		t.Fatalf("welcome offers %v", name)
	}
	say(`{"type":"block.create","id":2,"timeout_ms":30000,"session_id":"session:1","block_id":"block:1","creator":"com.example.echo","flavor":"echo"}`)
	if m := hear(); m["id"] != float64(2) || m["error"] != nil {
		t.Fatalf("block.create got %v", m)
	}
	say(`{"type":"block.event","block_id":"block:1","seq":1,"event":{"type":"session_attached","payload":{}}}`)
	if m := hear(); m["type"] != "ack" || m["seq"] != float64(1) {
		t.Fatalf("block.event got %v", m)
	}
	say(`{"type":"terminal.open","id":4,"timeout_ms":5000,"block_id":"block:1","stream_id":2,"token":"va39Y47rNcodufSbceL7Ng","size":{"columns":80,"rows":24,"cell_width":8,"cell_height":16}}`)
	if m := hear(); m["id"] != float64(4) || m["error"] != nil {
		t.Fatalf("terminal.open got %v", m)
	}

	conn, err := listener.Accept()
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	greeting := make([]byte, 17)
	if _, err := io.ReadFull(conn, greeting); err != nil {
		t.Fatal(err)
	}
	if hex.EncodeToString(greeting) != "01bdadfd638eeb35ca1db9f49b71e2fb36" {
		t.Errorf("the connection opened with %x", greeting)
	}
	conn.Write([]byte{1, 0, 0, 0, 1, 'j'})
	output := make([]byte, 5)
	if _, err := io.ReadFull(conn, output); err != nil {
		t.Fatal(err)
	}
	if string(output) != "got j" {
		t.Errorf("the UI wrote %q", output)
	}
	conn.Write([]byte{1, 0, 0, 0, 1, 'q'})
	closed := hear()
	if closed["type"] != "data.closed" || closed["terminal_result"] != "done" || closed["count"] != float64(5) || closed["stream_id"] != float64(2) {
		t.Errorf("after q the plugin said %v", closed)
	}

	say(`{"type":"block.close","id":5,"timeout_ms":3000,"block_id":"block:1"}`)
	if m := hear(); m["id"] != float64(5) {
		t.Fatalf("block.close got %v", m)
	}
	say(`{"type":"shutdown","grace_ms":1000}`)
	if m := hear(); m["type"] != "bye" {
		t.Fatalf("shutdown got %v", m)
	}
	if err := <-served; err != nil {
		t.Errorf("Serve returned %v", err)
	}
}
