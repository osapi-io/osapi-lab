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

// Package server is the MCP server of the lab: the tools that read and run
// the lab, over streamable HTTP, for callers on the tailnet. Each request
// names its caller through the local API of Tailscale, and each call of a
// tool writes one line of audit.
package server

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net/http"
	"time"

	"github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/osapi-io/osapi-lab/internal/audit"
	"github.com/osapi-io/osapi-lab/internal/tailnet"
)

// Name is the name of the server, as MCP clients see it.
const Name = "osapi-lab"

// Path is the path of the MCP endpoint.
const Path = "/mcp"

// callerHeader carries the caller of a request, as Tailscale names it, from
// the HTTP handler to the tools. The handler deletes the header that a
// client sends, so a caller cannot name itself.
const callerHeader = "X-Osapi-Lab-Caller"

// Server holds what the tools use.
type Server struct {
	Lab     Lab
	GitHub  GitHub
	Tailnet tailnet.Resolver
	Audit   *audit.Log
	Logger  *slog.Logger
	// Version is the version of the server, as MCP clients see it.
	Version string
	// Now is the clock of the audit and of the times that a tool reads.
	Now func() time.Time
}

// Handler returns the HTTP handler of the server: MCP over streamable
// HTTP, for each caller that the tailnet names.
func (s *Server) Handler() http.Handler {
	srv := mcp.NewServer(&mcp.Implementation{Name: Name, Version: s.Version}, &mcp.ServerOptions{
		Instructions: instructions,
		Logger:       s.Logger,
	})
	s.addLabStatus(srv)
	s.addIntSummary(srv)
	s.addDenials(srv)
	s.addPRStatus(srv)

	mcpHandler := mcp.NewStreamableHTTPHandler(
		func(*http.Request) *mcp.Server { return srv },
		&mcp.StreamableHTTPOptions{Logger: s.Logger},
	)

	mux := http.NewServeMux()
	mux.Handle(Path, s.identify(mcpHandler))

	return mux
}

// instructions tells a client what the server is for.
const instructions = `The tools of the osapi lab: a hub with the controller of osapi, and VMs ` +
	`with one agent each. lab_status tells who holds the lab and which build runs where. ` +
	`int_summary reads the result of the integration suite, split into new and known failures. ` +
	`denials reads SELinux and AppArmor denials on the VMs. pr_status tells if a pull request ` +
	`of osapi-io can merge: its review labels, the review comments that name its head, and its checks. ` +
	`No tool removes the lab or changes its security settings: a person does that.`

// identify names the caller of each request through Tailscale, and refuses
// a request from an address that is not a peer of the tailnet.
func (s *Server) identify(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		r.Header.Del(callerHeader)
		caller, err := s.Tailnet.WhoIs(r.Context(), r.RemoteAddr)
		if err != nil {
			s.Logger.Warn(
				"refused a request that is not from the tailnet",
				"addr",
				r.RemoteAddr,
				"error",
				err,
			)
			http.Error(w, "the lab answers only peers of its tailnet", http.StatusForbidden)

			return
		}
		// A Caller has only strings, which always marshal.
		data, _ := json.Marshal(caller) //nolint:errcheck
		r.Header.Set(callerHeader, string(data))
		next.ServeHTTP(w, r)
	})
}

// handler is the body of a tool: its typed input, its typed output.
type handler[In, Out any] func(ctx context.Context, in In) (Out, error)

// addTool adds a tool whose each call writes one line of audit, with the
// caller, the input and the outcome. A call whose audit line cannot be
// written fails.
func addTool[In, Out any](
	s *Server,
	srv *mcp.Server,
	tool *mcp.Tool,
	h handler[In, Out],
) {
	mcp.AddTool(srv, tool, func(
		ctx context.Context,
		req *mcp.CallToolRequest,
		in In,
	) (*mcp.CallToolResult, Out, error) {
		start := s.Now()
		out, err := h(ctx, in)

		entry := audit.Entry{
			Time:     start.UTC(),
			Caller:   callerOf(req),
			Tool:     tool.Name,
			Input:    req.Params.Arguments,
			Outcome:  audit.OutcomeOK,
			Duration: s.Now().Sub(start).String(),
		}
		if err != nil {
			entry.Outcome, entry.Error = audit.OutcomeError, err.Error()
		}
		if auditErr := s.Audit.Write(entry); auditErr != nil {
			var zero Out

			return nil, zero, fmt.Errorf("%s: %w", tool.Name, auditErr)
		}

		return nil, out, err
	})
}

// callerOf reads the caller that identify wrote into the request.
func callerOf(req *mcp.CallToolRequest) tailnet.Caller {
	var caller tailnet.Caller
	if req.Extra == nil || req.Extra.Header == nil {
		return caller
	}
	if err := json.Unmarshal([]byte(req.Extra.Header.Get(callerHeader)), &caller); err != nil {
		return tailnet.Caller{}
	}

	return caller
}
