package relay_test

import (
	"context"
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/suite"

	"github.com/osapi-io/osapi/pkg/sdk/extension/sink"

	"example.com/acme/osapi-sample/relay"
)

type RelayPublicTestSuite struct {
	suite.Suite
}

func (s *RelayPublicTestSuite) TestCheck() {
	tests := []struct {
		name    string
		path    string
		wantErr string
	}{
		{name: "when the path is absolute, there is no problem", path: "/var/log/osapi/audit.jsonl"},
		{name: "when the path is relative, it is a problem", path: "audit.jsonl", wantErr: "path is not absolute"},
	}

	for _, tc := range tests {
		s.Run(tc.name, func() {
			err := relay.Check(relay.Config{Path: tc.path})
			if tc.wantErr == "" {
				s.NoError(err)

				return
			}
			s.ErrorContains(err, tc.wantErr)
		})
	}
}

func (s *RelayPublicTestSuite) TestOpen() {
	tests := []struct {
		name    string
		dir     bool
		want    string
		wantErr bool
	}{
		{name: "when a batch comes, each entry is one line of the file", want: "{\"seq\":1}\n{\"seq\":2}\n"},
		{name: "when the file does not open, the batch fails", dir: true, wantErr: true},
	}

	for _, tc := range tests {
		s.Run(tc.name, func() {
			path := filepath.Join(s.T().TempDir(), "audit.jsonl")
			if tc.dir {
				s.Require().NoError(os.Mkdir(path, 0o700))
			}
			out, err := relay.Open(relay.Config{Path: path}, sink.Env{})
			s.Require().NoError(err)
			s.Equal(path, out.Destination)
			err = out.Send(context.Background(), []sink.Entry{
				{Seq: 1, JSON: []byte(`{"seq":1}`)}, {Seq: 2, JSON: []byte(`{"seq":2}`)},
			})
			if tc.wantErr {
				s.Error(err)

				return
			}
			s.Require().NoError(err)
			data, err := os.ReadFile(path)
			s.Require().NoError(err)
			s.Equal(tc.want, string(data))
		})
	}
}

func TestRelayPublicTestSuite(t *testing.T) {
	suite.Run(t, new(RelayPublicTestSuite))
}
