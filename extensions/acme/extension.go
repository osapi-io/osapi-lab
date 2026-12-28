// Package extension is the extension acme of osapi. It imports each
// part, so osapi xbuild --with example.com/acme/osapi-sample compiles each
// part in. A part of a behavior or a group is its gen package, which go tool
// osapi extension generate writes.
package extension

import (
	_ "example.com/acme/osapi-sample/greet/gen"
	_ "example.com/acme/osapi-sample/pidmax/gen"
	_ "example.com/acme/osapi-sample/swaps"
	_ "example.com/acme/osapi-sample/tick"
)
