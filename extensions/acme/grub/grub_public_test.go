package grub_test

import (
	"testing"

	"github.com/stretchr/testify/suite"

	"github.com/osapi-io/osapi/pkg/sdk/extension/extensiontest"

	"example.com/acme/osapi-sample/grub"
)

type GrubPublicTestSuite struct {
	suite.Suite
}

// TestBehavior checks the definition, and runs every example and refusal on
// a fake host with each platform's provider, through the methods.
func (s *GrubPublicTestSuite) TestBehavior() {
	tests := []struct {
		name         string
		validateFunc func()
	}{
		{
			name: "the behavior is registered and valid, and each example holds on each platform",
			validateFunc: func() {
				extensiontest.Check(s.T(), grub.Behavior)
			},
		},
	}

	for _, tc := range tests {
		s.Run(tc.name, tc.validateFunc)
	}
}

func TestGrubPublicTestSuite(t *testing.T) {
	suite.Run(t, new(GrubPublicTestSuite))
}
