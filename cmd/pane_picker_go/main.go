package main

import (
	"fmt"
	"os"
	"runtime/debug"

	"github.com/rin2yh/rex-plugins/internal/blockplugin"
)

const creatorName = "com.github.rin2yh.pane-picker-go"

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
	rex := rexSource{run: rexCLI(), exclude: creatorName}
	plugin := blockplugin.Plugin{Version: version(), Creators: []blockplugin.Creator{{
		Name:        creatorName,
		Title:       "Pane Picker",
		Description: "Lists the panes of every session and tab and jumps to the one you pick.",
		Flavors: []blockplugin.Flavor{{
			Name:        "panes",
			Title:       "Panes",
			Description: "Lists the panes of every session and tab and jumps to the one you pick.",
			UI:          []string{"terminal"},
		}},
		Open: func(block blockplugin.Block) (blockplugin.UI, error) {
			return newPicker(rex, block.ClientID), nil
		},
	}}}
	if err := plugin.Serve(in, out); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
