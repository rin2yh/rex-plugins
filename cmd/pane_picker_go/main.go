package main

import (
	"fmt"
	"os"
	"runtime/debug"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

func version() string {
	info, ok := debug.ReadBuildInfo()
	if !ok || info.Main.Version == "" {
		return "(devel)"
	}
	return info.Main.Version
}

func main() {
	pipes, ok := os.LookupEnv("REX_PLUGIN_PIPES")
	if !ok {
		fmt.Fprintf(os.Stderr, "pane_picker_go %s is a Rex block plugin. Rex starts it from rex.plugin, so it has nothing to do when run by hand.\n", version())
		os.Exit(2)
	}
	in, out, err := blockplugin.Pipes(pipes)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(2)
	}
	if err := (blockplugin.Plugin{Version: version()}).Serve(in, out); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
