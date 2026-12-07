// Copyright (c) 2026 John Dewey

// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to
// deal in the Software without restriction, including without limitation the
// rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
// sell copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:

// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.

// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
// FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
// DEALINGS IN THE SOFTWARE.

// Package tailnet reads identities from the Tailscale of this machine: the
// caller of a request, and the tailnet addresses that the server listens on.
package tailnet

import (
	"context"
	"net/netip"

	"tailscale.com/client/tailscale/apitype"
	"tailscale.com/ipn/ipnstate"
)

// Caller is the tailnet identity of the peer that sent a request.
type Caller struct {
	// Login is the login name of the user that owns the peer, such as
	// alice@example.com. A tagged peer has no user: Login is then empty.
	Login string `json:"login,omitempty"`
	// Node is the name of the peer in the tailnet.
	Node string `json:"node"`
	// Tags are the ACL tags of a tagged peer.
	Tags []string `json:"tags,omitempty"`
	// Addr is the address and port that the request came from.
	Addr string `json:"addr"`
}

// Resolver reads the tailnet: who a peer is, and the addresses of this
// machine.
type Resolver interface {
	// WhoIs returns the caller at remoteAddr, an ip:port. It fails when the
	// address is not a peer of the tailnet.
	WhoIs(
		ctx context.Context,
		remoteAddr string,
	) (Caller, error)
	// Addrs returns the tailnet addresses of this machine.
	Addrs(ctx context.Context) ([]netip.Addr, error)
}

// localAPI is the part of the Tailscale local API that Local uses.
type localAPI interface {
	WhoIs(
		ctx context.Context,
		remoteAddr string,
	) (*apitype.WhoIsResponse, error)
	StatusWithoutPeers(ctx context.Context) (*ipnstate.Status, error)
}
