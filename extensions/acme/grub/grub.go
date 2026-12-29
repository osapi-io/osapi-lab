// Package grub is the behavior acme.grub: the defaults of GRUB on a host,
// from /etc/default/grub.
package grub

import (
	"context"
	"errors"
	"io/fs"

	"github.com/avfs/avfs"

	"github.com/osapi-io/osapi/pkg/sdk/extension/behavior"
	"github.com/osapi-io/osapi/pkg/sdk/types"
)

// path is the file that the behavior reads. ReadsFiles declares it, so the
// SELinux and the AppArmor policy of the agent let the agent read it. The
// policy of a build with no extension has neither the path nor its SELinux
// type, bootloader_etc_t. Thus a build that does not declare the read fails
// the denials step of just xbuild.
const path = "/etc/default/grub"

// Behavior is the definition of acme.grub.
var Behavior = behavior.Register(behavior.Define(
	"acme.grub", "The defaults of GRUB on the host",
	behavior.Node,
	behavior.API,
	behavior.CLI,
	behavior.Area(types.AreaConfig),
	behavior.Platform(behavior.PlatformLinux, newLinux),
	behavior.ReadsFiles(path),
	behavior.Read("get", Get).
		Describe("Get the defaults of GRUB on the host").
		Example("A host with defaults of GRUB", GetInput{}, Entry{Text: "GRUB_TIMEOUT=5\n"},
			behavior.Exists(path, "GRUB_TIMEOUT=5\n"),
		).
		Example("A host with no defaults of GRUB", GetInput{}, Entry{}),
))

// GetInput is the input of get.
type GetInput struct{}

// Entry is the defaults of GRUB on the host.
type Entry struct {
	Text string `json:"text" doc:"The text of the file, or empty when the host has none"`
}

// Provider reads the defaults of GRUB on the host.
type Provider interface {
	Read(ctx context.Context) (string, error)
}

// Get reads the defaults of GRUB on the host.
func Get(
	ctx context.Context,
	p Provider,
	_ GetInput,
) (Entry, error) {
	text, err := p.Read(ctx)

	return Entry{Text: text}, err
}

type linux struct {
	fs avfs.VFS
}

// newLinux builds the provider of a Linux host.
func newLinux(
	h behavior.Host,
) (Provider, error) {
	return &linux{fs: h.FS}, nil
}

func (l *linux) Read(
	_ context.Context,
) (string, error) {
	data, err := l.fs.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return "", nil
	}

	return string(data), err
}
