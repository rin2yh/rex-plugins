package blockplugin

import (
	"bytes"
	"errors"
	"io"
	"strings"
	"testing"
)

const hello = `{"type":"hello","api_revision":77,"api_min_revision":72,"rex_version":"1.1.0-preview.5","name":"pane_picker","state_dir":"/state","scratch_dir":"/scratch","host_id":"bb042798-6595-4429-a3ec-5e1b0edcfc78","sessions_saved":true,"data_endpoint":"/run/0.sock"}`

func serve(t *testing.T, input ...string) (string, error) {
	t.Helper()
	var out bytes.Buffer
	err := Plugin{Version: "v1.2.3"}.Serve(strings.NewReader(strings.Join(input, "\n")+"\n"), &out)
	return out.String(), err
}

func TestServe(t *testing.T) {
	tests := []struct {
		name  string
		input []string
		want  string
	}{
		{
			name:  "answers hello with welcome and shutdown with bye",
			input: []string{hello, `{"type":"shutdown","grace_ms":1000}`},
			want: `{"type":"welcome","api_revision":77,"version":"v1.2.3","creators":[]}` + "\n" +
				`{"type":"bye","reason":"shutdown"}` + "\n",
		},
		{
			name:  "chooses the host's revision when the host is older",
			input: []string{`{"type":"hello","api_revision":74,"api_min_revision":72}`, `{"type":"shutdown"}`},
			want: `{"type":"welcome","api_revision":74,"version":"v1.2.3","creators":[]}` + "\n" +
				`{"type":"bye","reason":"shutdown"}` + "\n",
		},
		{
			name:  "replies to each ping with its id",
			input: []string{`{"type":"ping","id":1,"timeout_ms":10000}`, `{"type":"ping","id":2,"timeout_ms":10000}`, `{"type":"shutdown"}`},
			want: `{"type":"reply","id":1}` + "\n" +
				`{"type":"reply","id":2}` + "\n" +
				`{"type":"bye","reason":"shutdown"}` + "\n",
		},
		{
			name:  "skips stopping, unknown types, and lines that are not JSON",
			input: []string{`{"type":"stopping"}`, `{"type":"net.status"}`, `not json`, ``, `{"type":"shutdown"}`},
			want:  `{"type":"bye","reason":"shutdown"}` + "\n",
		},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, err := serve(t, tt.input...)
			if err != nil {
				t.Fatalf("Serve returned %v", err)
			}
			if got != tt.want {
				t.Errorf("Serve wrote\n%s\nwant\n%s", got, tt.want)
			}
		})
	}
}

func TestServeRefusesAHostThatNeedsANewerRevision(t *testing.T) {
	got, err := serve(t, `{"type":"hello","api_revision":90,"api_min_revision":78}`)
	if !errors.Is(err, ErrRefused) {
		t.Fatalf("Serve returned %v, want ErrRefused", err)
	}
	want := `{"type":"bye","reason":"Rex needs API revision 78 or newer and this plugin speaks 77, so update the plugin"}` + "\n"
	if got != want {
		t.Errorf("Serve wrote\n%s\nwant\n%s", got, want)
	}
}

func TestServeReportsAPipeThatClosesWithoutShutdown(t *testing.T) {
	_, err := serve(t, hello)
	if !errors.Is(err, io.ErrUnexpectedEOF) {
		t.Fatalf("Serve returned %v, want io.ErrUnexpectedEOF", err)
	}
}

func TestPipes(t *testing.T) {
	for _, value := range []string{"", "3", "3,", "a,4", "3,-1", "3,4,5"} {
		if _, _, err := Pipes(value); err == nil {
			t.Errorf("Pipes(%q) returned no error", value)
		}
	}
}
