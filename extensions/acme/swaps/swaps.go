// Package swaps is the acme.swaps extension of gohai: the swap areas of a
// host, from /proc/swaps. Its init registers it, so a program that
// imports the package, or a gohai binary that gohai xbuild built with it,
// has it.
package swaps

import (
	"context"
	"fmt"
	"strings"

	"github.com/osapi-io/gohai/pkg/gohai"
	"github.com/osapi-io/gohai/pkg/gohai/collector"
	"github.com/osapi-io/gohai/pkg/gohai/source"
)

// path is the file that the extension reads.
const path = "/proc/swaps"

// Info is the fact of acme.swaps. Give each exported field a JSON name in a
// json tag, and its doc in a doc tag: gohai extension get shows the doc.
type Info struct {
	Lines []string `json:"lines" doc:"The lines of /proc/swaps that are not empty: a header, then one line for each swap area."`
}

// Swaps is the extension acme.swaps. Read its fact with Swaps.From(facts),
// or run it alone with Swaps.Collect(ctx, src, nil): each gives a *Info.
// To run after a built-in, give collector.DependsOn(platform.Key), and read
// its fact in collect with platform.Key.From(prior). It reads only a file
// that each user can read, so it needs no privilege.
var Swaps = collector.New(
	"acme.swaps",
	collector.CategoryMisc,
	collect,
	collector.Unprivileged(),
	// A read that collect makes only on a host with content, such as a
	// command for each device that the file lists, goes here in
	// collector.ContentReads. A request through src.HTTP goes in
	// collector.Network.
)

func init() {
	gohai.Register(Swaps)
}

// collect reads the fact from the host of src, or gives nil when the host
// does not have it. It reads the host only through src, so that a test
// gives it a fake host.
func collect(
	_ context.Context,
	src source.Sources,
	_ collector.FactReader,
) (*Info, error) {
	b, err := src.FS.ReadFile(path)
	if collector.Absent(err) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("read %s: %w", path, err)
	}
	info := &Info{Lines: []string{}}
	for line := range strings.Lines(string(b)) {
		if line = strings.TrimSpace(line); line != "" {
			info.Lines = append(info.Lines, line)
		}
	}

	return info, nil
}
