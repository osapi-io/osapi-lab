// Package hostname is the acme.hostname extension of gohai: the static host
// name of a host, from /etc/hostname. Its init registers it, so a program
// that imports the package, or a gohai binary that gohai xbuild built with
// it, has it.
package hostname

import (
	"context"
	"fmt"
	"strings"

	"github.com/osapi-io/gohai/pkg/gohai"
	"github.com/osapi-io/gohai/pkg/gohai/collector"
	"github.com/osapi-io/gohai/pkg/gohai/source"
)

// path is the file that the extension reads. The policy of a build with no
// extension has neither the path nor its SELinux type, hostname_etc_t.
const path = "/etc/hostname"

// Info is the fact of acme.hostname. Give each exported field a JSON name in
// a json tag, and its doc in a doc tag: gohai extension get shows the doc.
type Info struct {
	Name string `json:"name" doc:"The static host name: the first line of /etc/hostname, with no white space around it."`
}

// Hostname is the extension acme.hostname. Read its fact with
// Hostname.From(facts), or run it alone with Hostname.Collect(ctx, src, nil):
// each gives a *Info. To run after a built-in, give
// collector.DependsOn(platform.Key), and read its fact in collect with
// platform.Key.From(prior). It reads only a file that each user can read, so
// it needs no privilege.
var Hostname = collector.New(
	"acme.hostname",
	collector.CategoryMisc,
	collect,
	collector.Unprivileged(),
	// A read that collect makes only on a host with content, such as a
	// command for each device that the file lists, goes here in
	// collector.ContentReads. A request through src.HTTP goes in
	// collector.Network.
)

func init() {
	gohai.Register(Hostname)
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
	first, _, _ := strings.Cut(string(b), "\n")

	return &Info{Name: strings.TrimSpace(first)}, nil
}
