# Contributing

Thank you for your contribution to osapi-lab.

## Before you start

- Read the [Code of Conduct](CODE_OF_CONDUCT.md). It applies to all
  communication in this repository.
- **Design pages.** The design pages of this repository are in
  [osapi-io/specs](https://github.com/osapi-io/specs), under
  `components/osapi-lab/`. Read them before you change the behavior. When you
  change the behavior, change the design page in the same work. A design page in
  this repository becomes incorrect when the code changes. No check finds the
  difference.
- **Examine the work that exists.** Look for a pull request or an issue about
  the change. If you find one, use what it says in your work.
- **Backward compatibility.** Make sure that your change does not stop a program
  that uses osapi-lab. A change that keeps compatibility is more likely to
  merge. If your change cannot keep it, open an issue first. Then the
  maintainers can discuss the API change before you do the work.

## Prerequisites

Install the tools with [mise]:

```bash
mise install
```

- **[Go].** It builds the MCP server of the lab, and runs its tests.
- **[uv].** A Python package runner. `just md-fmt` uses it to run [mdformat].
  The Ansible recipes use it to install Ansible into `ansible/.venv`, at the
  versions that `ansible/uv.lock` pins. Git ignores `ansible/.venv`.
- **[just].** The task runner. Use it to build, test and format.
- **[Packer].** It builds the Tart images of the VMs. `just test` checks the
  format of the templates.
- **[nats CLI].** It examines the NATS of the lab. `.envrc` gives it the address
  of the NATS of the lab, and its credentials.

mise does not supply [direnv]. Install it yourself. direnv loads `.envrc`. Then,
in this directory, `osapi` and `nats` send their requests to the lab.

To check a change, you need a lab. [Run the lab](#run-the-lab) tells how to make
one.

### Coding agents

This repository works with any coding agent that reads `AGENTS.md`. `CLAUDE.md`
only points to `AGENTS.md`. Prepare your agent as its documentation tells you.
This repository does not need a plugin or an extension.

## Setup

Download the shared justfiles and install the dependencies:

```bash
just fetch
just deps
```

## Project structure

- **`main.go`**: the MCP server of the lab, its flags and its listeners.
- **`internal/`**: the packages of the server.
  - `server`: the MCP tools, the identity of each caller, and the audit of each
    call.
  - `lab`: reads the lab from the checkout, the hub and the VMs.
  - `github`: reads a pull request through `gh api`.
  - `tailnet`, `localpeer` and `caller`: who sent a request.
  - `audit`, `command` and `pattern`: the audit log, the commands that the tools
    run, and the regular expressions.
  - `feedback`: the notes of the `feedback` tool, in `.lab/mcp/feedback.log`.
- **`ansible/`**: the roles and playbooks of the lab.
- **`packer/`**: the templates of the images of the VMs.
- **`known-failures.yaml`**: the known failures of osapi's integration suite,
  each with its issue.

## Run the lab

You need a lab to check a change. The lab is also where osapi runs on real
machines before a release.

### Make the lab

The hub is a Mac on Apple Silicon. Enable Remote Login on the hub. Then, on the
hub, run:

```bash
brew install cirruslabs/cli/tart mise
echo "$(whoami) ALL=(ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/osapi-lab
sudo chmod 0440 /etc/sudoers.d/osapi-lab
sudo visudo -cf /etc/sudoers.d/osapi-lab               # make sure that sudoers is correct
```

The lab must use sudo on the hub without a password, because the firewall of the
hub must admit each new build. Ansible runs a different command through sudo
each time. Thus a sudoers rule for one command is not sufficient. Make the rule
for the user that `ansible_user` in your inventory names.

On your machine, in this repository, run:

```bash
mise install                                           # go, just, uv, packer
cp ansible/inventory.example.yml ansible/inventory.yml # your hub and osapi checkout
direnv allow                                           # `osapi` here talks to the lab
just fetch deploy                                      # everything
```

`ansible/inventory.yml` is the only file that names your machines. Git ignores
it.

### Day to day

| You want to                                     | Run                             | Changes      |
| ----------------------------------------------- | ------------------------------- | ------------ |
| See every VM, its image and its osapi build     | `just list`                     | nothing      |
| Read the logs of the hub                        | `just logs`                     | nothing      |
| Send a request to the lab                       | `osapi client agent list`       | nothing      |
| Examine the NATS of the lab, as the controller  | `nats stream ls`, `nats kv ls`  | nothing      |
| Open a shell on a VM                            | `just ssh ubuntu-1`             | nothing      |
| See the trace of a request, controller to agent | `http://<lab_hub_addr>:16686`   | nothing      |
| Bring the lab to your checkout                  | `just deploy`                   | hub and VMs  |
| Put a new build into the running processes      | `just bump`                     | hub and VMs  |
| Bake each image again and replace each VM       | `just rebuild`                  | everything   |
| Restart the processes, with no build            | `just restart`                  | hub and VMs  |
| Stop processes and VMs, and start them again    | `just stop`, `just start`       | hub and VMs  |
| Run osapi's integration suite on each agent     | `just int`, `just int ubuntu-1` | the agents   |
| Run this machine as an agent too                | `just agent`                    | this machine |
| Give agents the tools of the lab over MCP       | `just mcp`, `just mcp-stop`     | this machine |
| Remove the lab from the hub                     | `just teardown`                 | the hub      |

Do not keep work inside a VM. A VM is its image: `deploy` replaces a VM with a
clone of its new image when your osapi checkout or `packer/` changed, and
`rebuild` replaces each VM. You then lose all changes inside the VMs.

`debian-lts` is the exception. It has `upgrade_in_place: true` in
`ansible/group_vars/all.yml`. `deploy` does not replace it. `deploy` copies the
new linux build into it, restarts its agent, and waits until the agent is
`Ready`. The run fails if the agent does not come back. Thus `debian-lts` keeps
its machine ID, its consumers and its job history, as a host that an operator
upgrades. Its `IMAGE` in `just list` stays the image of its first clone, and its
`OSAPI` is the last build. `just rebuild` replaces it, and its history starts
again.

If the checkout and `packer/` did not change, `deploy` changes nothing. `just`
with no arguments lists all the recipes, not only these.

### Drive the lab from an agent

`just mcp` builds the MCP server of the lab, admits it through the macOS
firewall, and runs it under launchd on this machine. It listens on port 8765 on
the tailnet addresses of this machine and on `127.0.0.1`. An agent on this
machine connects over loopback, because Tailscale does not deliver a connection
from a machine to its own tailnet address:

```bash
claude mcp add --transport http osapi-lab http://127.0.0.1:8765/mcp
```

An agent on a different machine of the tailnet connects to the tailnet name:

```bash
claude mcp add --transport http osapi-lab http://<this-machine>.<tailnet>.ts.net:8765/mcp
```

Each call of a tool writes one line to `.lab/mcp/audit.log`, with its caller.
For a tailnet peer, the caller is the identity that Tailscale names. For a
loopback peer, it is the local user, the process ID and the command of the
process that holds the connection. `known-failures.yaml` names each known
failure of the integration suite, with its issue. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md#the-mcp-server)
lists the tools.

### Change one part of the lab

`deploy`, `bump`, `rebuild`, `restart`, `stop` and `start` each take targets.
With no target, a recipe does its work on each part of the lab. A target limits
it to that part:

| Target       | The part                                    |
| ------------ | ------------------------------------------- |
| `nats`       | the NATS server on the hub                  |
| `controller` | the controller on the hub, with the API     |
| `ui`         | the controller, because osapi embeds the UI |
| `jaeger`     | the trace collector on the hub              |
| `hub`        | `nats`, `controller` and `jaeger`           |
| `vms`        | each VM                                     |
| a VM's name  | that VM, such as `ubuntu-1` or `debian-lts` |
| `client`     | the configs on this machine                 |

For example:

```sh
just deploy ui                  # builds darwin, restarts the controller only
just bump ubuntu-1 fedora-1     # the new build into two VMs
just rebuild debian-lts         # a new image and a new clone of debian-lts
just restart nats               # restarts NATS, and waits for each agent
just stop fedora-1              # stops the VM; launchd does not start it again
just start fedora-1             # starts it again, and waits for its agent
```

A run on a part changes only that part. A process on the hub restarts only when
it is a target and its binary, its config, its certificate or its credentials
changed, or in a `restart`. A run on the hub waits until each agent is `Ready`
again. The build compiles linux only when the run reaches a VM, so a `deploy ui`
takes about 30 seconds.

`ansible/playbooks/lab.yml` does each of these. A recipe gives it the mode, the
VMs in `lab_only` and the parts as tags. An argument that starts with `-` goes
to Ansible, such as `just deploy vms -e build_force=true`.

### One run at a time

Only one run can change the images and the VMs. `deploy`, `bump`, `rebuild`,
`restart`, `build` and `teardown` take a lock on the hub, `~/.osapi-lab/lock`,
and give it back when they end. A second run stops with the name of the run that
holds the lock: its machine, its process, its build and its start time. Two runs
at once delete each other's images (#38).

A run that stops before its end keeps the lock. The next run on the same machine
sees that the process is gone, and breaks the lock. A lock from a run on a
different machine stays. Make sure that no run is active, then break it:

```bash
just ansible-run deploy -e lab_lock_break=true
```

A run that deletes the images of a different build also keeps each image that a
build recorded in the last hour.

### Read `just list`

```
VM         STATE    ADDRESS         RUN BY   AGENT   IMAGE                  OSAPI
ubuntu-1   running  192.168.64.11   launchd  active  img-ubuntu-1-9f0db41f0 v0.2.1-…-9f0db41f0ab1

images on the hub: img-debian-1-9f0db41f0, img-fedora-1-9f0db41f0, img-ubuntu-1-9f0db41f0
last build here:   feat/behavior-registration@9f0db41f0 (tag 9f0db41f0)
```

A VM in good condition has `STATE` `running`, `RUN BY` `launchd` and `AGENT`
`active`. Its `IMAGE` ends in the tag of the last build here. Its `OSAPI`
version contains that commit. If the values are different, find the row in this
table:

| You see                               | It means                                        | Run           |
| ------------------------------------- | ----------------------------------------------- | ------------- |
| `IMAGE` tag older than the last build | the VMs run an earlier build (not `debian-lts`) | `just deploy` |
| `RUN BY manual`, or `STATE absent`    | launchd does not run the VM, or the VM is gone  | `just deploy` |
| `AGENT` is not `active`               | the agent stopped; read the logs of the hub     | `just logs`   |

## Make a change

The lab is a set of Ansible roles and playbooks under `ansible/`. `just` runs
them. The Packer templates are under `packer/`. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md)
tells how the parts work together. This section tells how to change them.

**Configure a VM in its image, not after it boots.** `packer/lab.pkr.hcl` builds
one image for each VM with the provisioners of Packer: `file` copies each file
in, and `shell` runs short `inline` steps. `templatefile()` renders the config
of the agent from `packer/agent.yaml.pkrtpl.hcl`. A difference between
distributions is a map in `locals`, not a `case` in a script. Ansible makes only
what must exist outside the image, a join token for each VM, and passes its join
string to the build in `PKR_VAR_join`. Then it clones the VMs. Each VM joins at
its first boot, as a host of an operator does. Nothing logs in to a running VM
to change it.

**Pull a base image if you can.** The images of Ubuntu, Debian and Fedora start
from the Tart images of Cirrus Labs. Cirrus Labs publishes no openSUSE image.
Thus `packer/bases/opensuse` has the source of a base that the hub makes: the
URL and the checksum of the official qcow2 cloud image of openSUSE, and a
cloud-init seed. The `tart_base` role downloads the image, writes it as the raw
disk of a Tart VM, and boots it one time with the seed. The seed makes the
`admin` account and stops the VM. A change to a file in that directory makes a
new base, and the images that use it bake again.

**Put behavior in a role. A playbook only lists roles.** A role is the unit that
you use again. The general roles are `packer`, `tart_vm`, `tart_base`, `launchd`
and `firewall`. They know nothing about osapi. They get their inputs as
variables. Each role declares these variables with defaults in its
`defaults/main.yml`. The osapi roles (`build`, `secrets`, `hub`, `lab_vm`,
`client`) use the general roles. Make a new role a general role, unless it must
know about osapi.

**Make each role safe to run two times.** A task reports `changed` only when it
changed something. Thus the second run of a playbook reports `changed=0`.

**Only `ansible/inventory.yml` names machines. No committed file names them.**
If a person must give a value for a new setting, put the setting in
`inventory.example.yml` with a placeholder.

### Check a change

`just test` runs all the checks:

- the Go checks of the MCP server: `go mod tidy`, the names of the test files,
  the format, the lint, dead code, and the unit tests at 100% coverage
- the format of the markdown and the justfiles
- the `production` profile of ansible-lint, which parses every playbook
- the format of the Packer templates

CI runs all the checks except the format of the Packer templates. CI has no Mac
and no VMs. Thus also run the change on a lab:

| You changed        | Run                                               |
| ------------------ | ------------------------------------------------- |
| `packer/`          | `just deploy`, which bakes again                  |
| a role or playbook | `just deploy` with the target that uses it, twice |
| the MCP server     | `just mcp`, then call each tool that you changed  |

The second run of a playbook must report `changed=0`. Then make sure that the
lab is in good condition. [Read `just list`](#read-just-list) tells how.
`just ansible-run <name> --check --diff` shows what a run will change. It
changes nothing. In the pull request, tell what you ran.

Do not commit a file under `.lab/` or `ansible/inventory.yml`. They hold secrets
and machine names. Git ignores them.

## Code style

[gofumpt] formats the Go code. [golangci-lint] examines the Go code for
problems. CI makes sure that both pass.

```bash
just go-fmt-check   # Check formatting
just go-fmt         # Auto-fix formatting
just go-vet         # Run linter
just go-dead-check  # Fail on functions that nothing reaches
```

`.golangci.yml` lists the linters that run. Read the list there. A copy of the
list in a page becomes incorrect when the configuration changes. Formatting does
not apply to generated files (`*.gen.go`, `*.pb.go`).

Do not write `//nolint:revive`. It hides a problem and does not fix it. Fix the
name or the code. When a name must be different in an API, give it an explicit
name, such as a struct tag.

Do not write an em dash, in a page or in a Go comment. The generated docs come
from the comments, so a comment is a page too.

`go-dead-check` runs `deadcode`. It fails on each function that no `main` and no
test reaches, which no linter finds. Remove the function, or call it.

### Documentation

[mdformat] formats the markdown files, through `uvx`. CI makes sure that the
format is correct.

```bash
just md-fmt-check   # Check formatting
just md-fmt         # Auto-fix formatting
```

Write each page in Simplified Technical English, as
[the osapi-io constitution](https://github.com/osapi-io/specs/blob/main/CONSTITUTION.md)
requires.

## Code standards

### Function signatures

If a function has parameters, write its signature on more than one line. Put
each parameter on its own line. Put the last `)` and the return types on their
own line:

```go
func FunctionName(
    param1 type1,
    param2 type2,
) (returnType, error) {
}
```

A test entry point, such as `func TestServerPublicTestSuite(t *testing.T)`, is
the one exception. Write it on one line, as `go test` shows it. Each other
function with parameters has the signature on more than one line.

Write a function that has no parameters on one line:

```go
func Name() string {
}
```

Then a new parameter shows as one added line in a diff, not as a changed
signature.

### File names

Give a file the name of what it holds. Do not use `helpers.go`, `utils.go` or
names of that type. They tell where code is, not what it is. They also collect
code that has no other place.

`types.go` holds only type declarations: structs, interfaces, constants and
aliases. Put a function in a file that has the name of what the function does.

A test file has the name of the production file that it tests: `foo.go` has
`foo_public_test.go` and `foo_test.go`. `export_test.go` is the exception. If a
test file becomes too large to read, split the production file first. Then each
test file keeps its production file. `just go-test-name-check` fails a test file
that has no production file of the same name in its directory.

### Go patterns

- Do not call `panic` in code that is not a test. Return an error, also for a
  registration error or a programming error. `main` reports the error and exits
  with a code that is not zero. A `recover` that stops a panic from a dependency
  is permitted. The `forbidigo` linter fails a `panic` outside a test.
- Read and write files through [avfs], so that a test can use a file system in
  memory. This applies to tools that run at build time too: generators,
  scaffolders and the tools that write docs.
- Use NATS through [nats-client](https://github.com/osapi-io/nats-client). A
  package may import `nats.go` or `jetstream` for their types. A call that
  connects, creates a stream, a KV bucket or an object store, publishes or
  subscribes goes through nats-client. nats-client itself is the exception.
- Wrap errors with `fmt.Errorf("context: %w", err)`. Then the chain names each
  layer. `errors.Is` and `errors.As` can examine the chain.
- Return early. Do not put the successful path inside conditions.
- Give an unused parameter the name `_`.
- Put imports in three groups, with a blank line between them: the standard
  library, third-party packages, then local packages. The gci formatter of the
  lint checks the groups and their order.
- A package holds one kind of thing, and its name tells what. Do not make a
  package named `util`, `common`, `helpers` or `shared`.
- The name of a package is the last part of its path. An exported name does not
  repeat it inside a longer name: `atomicfile.Write`, not
  `atomicfile.WriteFileAtomic`. The main type can have the name of the package,
  as `time.Time` does.
- A caller does not need an alias. If two packages that a file imports have the
  same name, rename one of them. Mock packages are the exception. Each is named
  `mocks`, so a test that uses two of them gives one an alias. A clash with a
  package outside the module, or between two names that are both correct, also
  takes an alias.
- A directory can group packages that belong together. Do not put many packages
  under one package.
  [A Go package is one thing](https://github.com/osapi-io/specs/blob/main/CONSTITUTION.md#a-go-package-is-one-thing)
  tells why.
- A read of a store gives "not found" only when the store says that the item is
  absent. Return each other error of the read. If you do not, an outage looks
  like a missing item: a 404, a short list, or a delete that reports success.
- Give the ctx of the caller to each call that can block, such as a request, a
  read of a store or a command. Do not call `context.Background()` in a function
  that has a ctx. Then a stop or a timeout cancels the call. For work that must
  continue after the caller stops, use `context.WithoutCancel(ctx)`, and write a
  comment that tells why.
- A change of more than one file can stop after each write, for example when the
  process stops or the disk is full. Put the writes in an order where each state
  between two writes is valid. If no order is valid, write a record first, and
  let the next run read the record and complete the change.

### Test doubles

For an interface that this organization defines, generate the double with
`mockgen` and commit it. Do not write a struct by hand for it.

A generated mock is in a `mocks` package next to the code that it mocks. A
`generate.go` file in that package holds the directive:

```go
package mocks

//go:generate go tool go.uber.org/mock/mockgen -source=../types.go -destination=types.gen.go -package=mocks
```

The tool dependencies of the module supply the generator. Thus each checkout
runs the version that `go.mod` records. The names of the generated files end in
`.gen.go`. Commit these files. Do not put mocks in `gen/`. That name is for API
code generation.

If the interface is **unexported**, a sibling package cannot hold the mock. The
mock must import the package to name the types of the interface. The tests of
the package must import the mock. Thus generate the mock into the package. Give
the mock a destination that only tests use. Then the mock library is not a
dependency of code that imports the package:

```go
// generate.go, in the package that declares the interface
package thispackage

//go:generate go tool go.uber.org/mock/mockgen -source=thing.go -destination=thing.gen_test.go -package=thispackage
```

In both cases, the directives are in a `generate.go` that holds no code. The
name of the generated file has `.gen`, so a reader knows not to edit it.

If many tests set the same expectations, write a constructor that returns a
configured mock. Do not write a type by hand for it. The generated mock is still
the type that satisfies the interface.

Write these three doubles by hand, because a generated one gives no advantage:

- A double for a standard library interface: `net.Conn`, `fs.File`, `io.Writer`,
  `slog.Handler`. These interfaces do not change when our code changes.
- A double that has a real implementation of the behavior under test, for
  example signatures from a key pair that the test generates.
- A recorder for a dependency that a goroutine calls, if the test cannot wait
  for that goroutine. A generated mock counts the calls at a time that the test
  cannot control. Write that reason where you define the recorder.

### File headers

Start each `.go` file with the MIT license header. Copy the words of the header
from a Go file in the repository, but not its year. In a file with a build tag,
put `//go:build` on line 1, then a blank line, then the header.

The year in the header of a file is the year that somebody created the file. A
new file gets the current year. Do not change the year after that, also when you
move or change the file. Do not copy the year from a different file or from
`LICENSE`. The files of a repository have different years.

`LICENSE` has the years of the project: the year of the first commit, a hyphen,
and the current year, such as `2025-2026`. When the two years are the same, it
has one year. Change the second year in the first change of each new year.

## Tests

```bash
just test           # Run all tests (lint + unit + coverage + markdown format)
just go-unit       # Run unit tests only
just go-unit-cov   # Generate coverage report
go test -run TestName -v ./...  # Run a single test
```

The coverage target is 100%. `just test` fails when the total coverage is less
than the target. Thus a change that adds code without tests fails on your
machine and in CI:

```bash
just go-unit-cov-check   # Report coverage and fail below the target
```

`.github/codecov.yml` and the shared `go` justfile module both declare the
target. Change the two together. Put the Codecov settings only in
`.github/codecov.yml`. A `codecov.yml` at the root replaces it, and nothing
fails. The `threshold` of `.github/codecov.yml` absorbs the rounding of Codecov
only. `just go-unit-cov-check` is the exact gate at the target.

`.coverignore` leaves out only code that no test is for, such as the generated
mocks and the examples. Do not add a file to it to make the total reach the
target. Write a test.

### Test file conventions

- Public tests: `*_public_test.go`, in package `<name>_test`. They test the
  exported API. Write this type of test first.
- Internal tests: `*_test.go`, in package `<name>`. Use them only for what the
  exported API cannot reach.
- A test in package `<name>_test` has a name that ends in `_public_test.go`. A
  `*_test.go` file is always an internal test.
- Suite names: `*_public_test.go` has `{Name}PublicTestSuite`, and `*_test.go`
  has `{Name}TestSuite`.
- Use `testify/suite` with table-driven cases.
- Do not write a custom assertion message. Write `s.Equal(want, got)`, not
  `s.Equal(want, got, "expected equal")`. The name of the row tells what failed.
- Each row can fail, and it tests what its name says. A row whose check passes
  for any result, or that keeps a defect as the expected result, is not a test.
- Use example values in a test, a sample, a comment and a page: `example.com`,
  `192.0.2.0/24`, `2001:db8::/32`, and users such as `alice`. Do not copy a
  value from a real host, such as its hostname, its address, its users or the
  names of its applications. The repository is public.
- Write one suite method for each function under test. Success, errors and edge
  cases are rows in one table, not different methods.
- `export_test.go` gives external tests access to unexported symbols, through an
  alias or a setter. Do not use an alias to test again what the test of the
  caller already reaches. Use it for a helper that has its own contract.

## Before you commit

Run `just ready` before you commit. It formats the markdown, the justfiles, the
roles and playbooks, and the Packer templates. Then run `just test`:

```bash
just ready
just test
```

## Branches

Make all changes on a branch. Make the branch from `main`. Give it the name
`type/short-description`, where `type` is the [Conventional Commits] type:

- `feat/add-retry-logic`
- `fix/null-pointer-crash`
- `docs/update-api-reference`
- `refactor/simplify-handler`
- `chore/update-dependencies`

## Commit messages

Use [Conventional Commits] with the 50/72 rule:

- **Subject line.** 50 characters or fewer, in the imperative mood, with no
  period at the end.
- **Body.** Wrap it at 72 characters. Put a blank line between the subject and
  the body.
- **Format.** `type(scope): description`.
- **Types.** `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`,
  `chore`.
- Tell what changed and why, not how.

Write commit messages that help the reader. Keep the number of commits in a pull
request small. Most pull requests have one commit. A large pull request can have
a few. Use squash and rebase to combine commits.

## Submit a pull request

- **Describe your changes.** Tell what changed and why. Then a reviewer does not
  have to read the diff to find the reason.
- **Links to issues and pull requests.** Link to related issues and pull
  requests. Tell how your change is different from that work, or how it adds to
  it.
- **What you ran on a hub.** Tell which recipes you ran on a hub. If nobody ran
  a recipe, nobody checked it.
- **Examples.** Add examples or screenshots that show the effect of your change.
- **Draft pull requests.** If your change is not complete but you want to
  discuss it, open the pull request as a draft. Start the discussion in a
  comment, not in the description. Then you can change the description later and
  keep the discussion.

## AI usage

We write this repository with the help of AI tools. The
[AI Usage Policy](AI_POLICY.md) applies to all contributions. Tell which tool
you used. Make sure that you can explain what your change does without the help
of an AI tool.

## FAQ

> I want to contribute. Where do I start?

All contributions are welcome, from a typo fix to a new feature. You can also
vote or comment on issues, or help answer questions.

> I need help. Where do I ask?

Open a [Discussion] on GitHub.

[avfs]: https://github.com/avfs/avfs
[conventional commits]: https://www.conventionalcommits.org
[direnv]: https://direnv.net
[discussion]: https://github.com/osapi-io/osapi-lab/discussions
[go]: https://go.dev
[gofumpt]: https://github.com/mvdan/gofumpt
[golangci-lint]: https://golangci-lint.run
[just]: https://just.systems
[mdformat]: https://pypi.org/project/mdformat/
[mise]: https://mise.jdx.dev
[nats cli]: https://github.com/nats-io/natscli
[packer]: https://developer.hashicorp.com/packer
[uv]: https://docs.astral.sh/uv/
