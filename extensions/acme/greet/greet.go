// Package greet is the endpoint group acme.greet of the controller.
package greet

import (
	"context"

	"github.com/osapi-io/osapi/pkg/sdk/extension/endpoint"
	"github.com/osapi-io/osapi/pkg/sdk/types"
)

// Group is the definition of acme.greet.
var Group = endpoint.Register(endpoint.Define(
	"acme.greet", "The greet of the controller",
	endpoint.Area(types.AreaFleet),
	endpoint.Uses[Deps](),
	endpoint.Get[ListInput, List]("list").
		Handle(Get).
		Describe("List the greet").
		Example(""),
))

// Deps is what the handlers use.
type Deps struct{}

// ListInput is the input of list.
type ListInput struct{}

// List is the greet of the controller.
type List struct {
	_ struct{} `schema:"AcmeGreetList"`

	Items []string `json:"items" doc:"The items."`
}

// Get lists the greet.
func Get(
	_ context.Context,
	_ Deps,
	_ ListInput,
) (List, error) {
	return List{Items: []string{"hello"}}, nil
}
