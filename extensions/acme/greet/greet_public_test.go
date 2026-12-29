package greet_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/suite"

	"example.com/acme/osapi-sample/greet"
)

type GreetPublicTestSuite struct {
	suite.Suite
}

func (s *GreetPublicTestSuite) TestGet() {
	tests := []struct {
		name         string
		validateFunc func(out greet.List, err error)
	}{
		{
			name: "when list is sent, the items are the answer",
			validateFunc: func(out greet.List, err error) {
				s.Require().NoError(err)
				s.Equal([]string{"hello"}, out.Items)
			},
		},
	}

	for _, tc := range tests {
		s.Run(tc.name, func() {
			tc.validateFunc(greet.Get(context.Background(), greet.Deps{}, greet.ListInput{}))
		})
	}
}

func TestGreetPublicTestSuite(t *testing.T) {
	suite.Run(t, new(GreetPublicTestSuite))
}
