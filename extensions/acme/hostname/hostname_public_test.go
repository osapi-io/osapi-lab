package hostname_test

import (
	"context"
	"testing"

	"github.com/osapi-io/gohai/pkg/gohai"
	"github.com/osapi-io/gohai/pkg/gohai/extensiontest"
	"github.com/osapi-io/gohai/pkg/gohai/source"
	"github.com/osapi-io/gohai/pkg/gohai/sourcetest"

	"example.com/acme/osapi-sample/hostname"
)

// TestRules checks the extension against the rules that gohai extension
// validate applies, with the fix of each.
func TestRules(t *testing.T) {
	extensiontest.Check(t, hostname.Hostname)
}

// TestCollect runs the extension through gohai on a fake host, as a caller
// does, and reads its fact typed.
func TestCollect(t *testing.T) {
	tests := []struct {
		name  string
		files map[string]string
		want  *hostname.Info
	}{
		{
			name:  "the first line of the file, with no white space, is the fact",
			files: map[string]string{"/etc/hostname": " web-1 \n# a comment\n"},
			want:  &hostname.Info{Name: "web-1"},
		},
		{
			name:  "a host with no file has no fact",
			files: map[string]string{},
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			g, err := gohai.New(
				gohai.WithCollectors(hostname.Hostname.Name()),
				gohai.WithSources(source.Sources{FS: sourcetest.FS(t, tt.files)}),
			)
			if err != nil {
				t.Fatal(err)
			}
			facts, err := g.Collect(context.Background())
			if err != nil {
				t.Fatal(err)
			}
			info, err := hostname.Hostname.From(facts)
			if err != nil {
				t.Fatal(err)
			}
			switch {
			case tt.want == nil && info != nil:
				t.Fatalf("want no fact, got %+v", info)
			case tt.want != nil && (info == nil || *info != *tt.want):
				t.Fatalf("want %+v, got %+v", tt.want, info)
			}
		})
	}
}
