package tick_test

import (
	"context"
	"testing"

	"github.com/stretchr/testify/suite"

	"github.com/osapi-io/osapi/pkg/sdk/extension/reconciler"

	"example.com/acme/osapi-sample/tick"
)

type TickPublicTestSuite struct {
	suite.Suite
}

func (s *TickPublicTestSuite) TestReconcile() {
	tests := []struct {
		name         string
		validateFunc func(res reconciler.Result, err error)
	}{
		{
			name: "when the key comes, it does nothing and is done",
			validateFunc: func(res reconciler.Result, err error) {
				s.Require().NoError(err)
				s.Equal(reconciler.Result{}, res)
			},
		},
	}

	for _, tc := range tests {
		s.Run(tc.name, func() {
			tc.validateFunc(tick.Reconcile(context.Background(), tick.Deps{}, reconciler.Request{}))
		})
	}
}

func TestTickPublicTestSuite(t *testing.T) {
	suite.Run(t, new(TickPublicTestSuite))
}
