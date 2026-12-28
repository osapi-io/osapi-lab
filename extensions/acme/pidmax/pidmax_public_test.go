package pidmax_test

import (
	"testing"

	"github.com/stretchr/testify/suite"

	"example.com/acme/osapi-sample/pidmax"

	"github.com/osapi-io/osapi/pkg/sdk/extension/extensiontest"
)

type PidmaxPublicTestSuite struct {
	suite.Suite
}

// TestBehavior checks the definition, and runs every example and refusal on
// a fake host with each platform's provider, through the methods.
func (s *PidmaxPublicTestSuite) TestBehavior() {
	tests := []struct {
		name         string
		validateFunc func()
	}{
		{
			name: "the behavior is registered and valid, and each example holds on each platform",
			validateFunc: func() {
				extensiontest.Check(s.T(), pidmax.Behavior)
			},
		},
	}

	for _, tc := range tests {
		s.Run(tc.name, tc.validateFunc)
	}
}

func TestPidmaxPublicTestSuite(t *testing.T) {
	suite.Run(t, new(PidmaxPublicTestSuite))
}
