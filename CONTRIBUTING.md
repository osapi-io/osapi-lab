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
- **Keep each release compatible.** From v0.4.0, a release of osapi keeps what
  the last minor release gives its users, because a team builds its platform on
  a release
  ([ADR 0082](https://github.com/osapi-io/specs/blob/main/adr/0082-each-release-is-compatible-with-the-last-minor.md)).
  The rule covers the API, the SDK and the CLI commands with their flags and
  their `--json` output. It also covers the config keys, the cluster file, the
  join string, the NATS subjects and KV keys that components share, and the
  stored state. A form that a change removes or renames keeps working, with a
  warning, for one minor release. The next minor release removes it. A
  controller works with the agents of the last minor release. Stored state moves
  only through a migration. A form that no release has, such as a form that only
  `main` has, changes everywhere in one change, with no deprecated flag and no
  field for old callers. For a change to the API, open an issue first. Then the
  maintainers can discuss it before you do the work.

## Prerequisites

Install the tools with [mise]:

```bash
mise install
```

- **[Go].** `just mcp` installs [osapi-mcp] with `go install`.
- **[uv].** A Python package runner. `just md-fmt` uses it to run [mdformat].
  The Ansible recipes use it to install Ansible into `ansible/.venv`, at the
  versions that `ansible/uv.lock` pins. Git ignores `ansible/.venv`.
- **[just].** The task runner. Use it to build, test and format.
- **[Packer].** It builds the Tart images of the VMs. `just test` checks the
  format of the templates.
- **[nats CLI].** It examines the NATS of the lab, through `just nats`.

mise does not supply [direnv]. Install it yourself. direnv loads `.envrc`. Then,
in this directory, `osapi` sends its requests to the lab.

To check a change, you need a lab. [Run the lab](#run-the-lab) tells how to make
one.

### Coding agents

This repository works with any coding agent that reads `AGENTS.md`. `CLAUDE.md`
points to `AGENTS.md` and to the osapi-io constitution. Prepare your agent as
its documentation tells you. This repository does not need a plugin or an
extension.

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

Install Tailscale on the hub and on your machine, and sign in on both. Then
[set up the tailnet](README.md#set-up-the-tailnet), which gives the VMs their
auth key.

The lab must use sudo on the hub without a password, because the firewall of the
hub must admit Jaeger. Ansible runs a different command through sudo each time.
Thus a sudoers rule for one command is not sufficient. Make the rule for the
user that `ansible_user` in your inventory names.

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

| You want to                                     | Run                                | Changes      |
| ----------------------------------------------- | ---------------------------------- | ------------ |
| See every VM, its image and its osapi build     | `just list`                        | nothing      |
| Read the logs of NATS and the controller        | `just logs`                        | nothing      |
| Send a request to the lab                       | `osapi client agent list`          | nothing      |
| Examine the NATS of the lab, as the controller  | `just nats stream info osapi-JOBS` | nothing      |
| Open a shell on a VM                            | `just ssh ubuntu-1`                | nothing      |
| See the trace of a request, controller to agent | `https://<lab_hub_addr>:16686`     | nothing      |
| Bring the lab to your checkout                  | `just deploy`                      | hub and VMs  |
| Put a new build into the running processes      | `just bump`                        | hub and VMs  |
| Bake each image again and replace each VM       | `just rebuild`                     | everything   |
| Restart the processes, with no build            | `just restart`                     | hub and VMs  |
| Stop processes and VMs, and start them again    | `just stop`, `just start`          | hub and VMs  |
| Run osapi's suite on each VM but `controller-1` | `just int`, `just int ubuntu-1`    | the agents   |
| Run one test of the suite, such as to fix it    | `LAB_INT_RUN=<regexp> just int`    | the agents   |
| Run the suite on a build with an extension      | `just xbuild ubuntu-1 fedora-1`    | hub and VMs  |
| Join a new VM at its first boot, then remove it | `just join-test`                   | a new VM     |
| Give agents the tools of the lab over MCP       | `just mcp`, `just mcp-stop`        | this machine |
| Let `just mcp` admit its builds (one time)      | `just firewall-sudoers`            | this machine |
| Remove the lab from the hub                     | `just teardown`                    | the hub      |

Do not keep work inside a VM. A VM is its image: `deploy` replaces a VM with a
clone of its new image when `packer/` or the `memory_gb` of the VM changed, and
`rebuild` replaces each VM. You then lose all changes inside the VMs.

`memory_gb` in `lab_vms` of `ansible/group_vars/all.yml` is the memory of each
VM. Packer bakes it into the image, and the clone gets it from the image.
`controller-1` has 4 GB, because NATS used close to 2 GB under `just int` on
five VMs. Each other VM has 2 GB. Each run checks the memory of each VM.

`controller-1`, which runs NATS, the controller and an agent, and `debian-lts`
are the exceptions. They have `upgrade_in_place: true` in
`ansible/group_vars/all.yml`. `deploy` does not replace them. It updates osapi
on them, and waits until each agent is `Ready`. The run fails if the agent does
not come back. Thus `debian-lts` keeps its machine ID, its consumers and its job
history, as a host that an operator upgrades. Its `IMAGE` in `just list` stays
the image of its first clone, and its `OSAPI` is the last build. `just rebuild`
replaces it, and its history starts again. Each of the two gets a new
`memory_gb` only from a rebuild.

`just restart`, `just stop` and `just start` do not use the cluster file.
`start` also joins a VM to the tailnet again, because Tailscale removes a VM
that was stopped for an hour.

`controller-1` has the NATS operator, the keys and the jobs of the lab. Thus
`just rebuild` does not replace it. `just rebuild controller-1` makes a new
cluster, and replaces each other VM too, because each agent must join again. It
also removes each VM that `lab_vms` of `ansible/group_vars/all.yml` does not
name, such as the old VM after you change a name. `deploy` refuses to run when
the lab has VMs and no `controller-1`, and names this command.

An image has no osapi, so a new build of your checkout bakes no image: `deploy`
then puts the build on each VM with the apply. If the checkout and `packer/` did
not change, `deploy` changes nothing. `just` with no arguments lists all the
recipes, not only these.

### Drive the lab from an agent

`just mcp` installs [osapi-mcp] at `mcp_version` of `ansible/group_vars/all.yml`
into `.lab/bin`, and runs it under launchd on this machine. It listens on port
8765 on the tailnet addresses of this machine and on `127.0.0.1`. An agent on
this machine connects over loopback, because Tailscale does not deliver a
connection from a machine to its own tailnet address:

```bash
claude mcp add --transport http osapi-lab http://127.0.0.1:8765/mcp
```

An agent on a different machine of the tailnet connects to the tailnet name:

```bash
claude mcp add --transport http osapi-lab http://<this-machine>.<tailnet>.ts.net:8765/mcp
```

The macOS firewall holds each connection from a peer to a binary that it did not
admit. `just mcp` admits the server on each run with `sudo -n socketfilterfw`.
Before the first `just mcp`, run this one time. It asks for your sudo password:

```bash
just firewall-sudoers
```

It writes `/etc/sudoers.d/osapi-lab-firewall`, and `visudo` checks the file
first. The rule lets your user run `socketfilterfw` with no password only for
`--add`, `--unblockapp` and `--getappblocked`, each with the one path
`.lab/bin/osapi-mcp` of this checkout. It does not allow a change to the global
state of the firewall. When you move the checkout, run it again. After the
admit, `just mcp` asks the hub to connect to the server. When no answer comes,
it tells why. The run does not fail, because loopback works without the admit.

osapi has an MCP server too. The controller of the lab serves each method of a
behavior as a tool at `/mcp`, so an agent can test a change as a customer does.
`deploy` and `just ssh` write its config to `.lab/config/mcp.json`. The file has
the admin token of the lab. Give it to the agent by its path, and do not print
it:

```bash
claude --mcp-config .lab/config/mcp.json
```

`known-failures.yaml` names each known failure of the integration suite, with
its issue, for the `int_summary` tool. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-mcp/server.md)
tells what each tool reads.

### Change one part of the lab

`deploy`, `bump`, `rebuild`, `restart`, `stop` and `start` each take targets.
With no target, a recipe does its work on each part of the lab. A target limits
it to that part:

| Target       | The part                                       |
| ------------ | ---------------------------------------------- |
| `nats`       | the NATS server on `controller-1`              |
| `controller` | the controller on `controller-1`, with the API |
| `ui`         | the controller, because osapi embeds the UI    |
| `jaeger`     | the trace collector on the hub                 |
| `hub`        | what the Mac itself runs, which is `jaeger`    |
| `vms`        | each VM                                        |
| a VM's name  | that VM, such as `ubuntu-1` or `debian-lts`    |
| `client`     | the configs on this machine                    |

For example:

```sh
just deploy ui                  # the new build, and no new image
just deploy ubuntu-1            # the new build, and a new clone if packer/ changed
just rebuild debian-lts         # a new image and a new clone of debian-lts
just restart nats               # restarts NATS, and waits for each agent
just stop fedora-1              # stops the VM; launchd does not start it again
just start fedora-1             # starts it again, and waits for its agent
```

A `deploy`, a `bump` and a `rebuild` write `.lab/config/osapi-cluster.yaml` and
run `osapi cluster apply` with it. The file has each VM, so each of these
recipes puts the build on each VM, and needs each VM to run. A target of
`deploy` limits only the images and the clones. `rebuild` takes only the names
of VMs. A run waits until each agent that it changed is `Ready` again.

`ansible/playbooks/lab.yml` does each of these. A recipe gives it the mode, the
VMs in `lab_only` and the parts as tags. An argument that starts with `-` goes
to Ansible, such as `just deploy vms -e build_force=true`.

### Run the lab on a NATS cluster

The lab has one NATS server, the one of osapi. `-e lab_nats=cluster` gives it
three servers on `controller-1`, as an admin with a cluster runs them:

```bash
just deploy -e lab_nats=cluster                 # three servers, and each agent joins again
just int ubuntu-1                               # the same suite
ssh -F .lab/ssh/config controller-1 sudo systemctl stop osapi-lab-nats@1
osapi client node hostname get --target ubuntu-1   # still answers
just deploy                                     # back to one server
```

Each `deploy`, `bump` and `rebuild` puts the lab in the mode that it names, and
one server is the default. Thus give the option in each of these runs of a
session.

Each mode has its own store. The first run of a mode starts with no jobs and no
audit log. The store of the other mode stays, and the lab uses it again after
the next change.

### Join a VM at its first boot

`just join-test` joins a new VM as osapi's guide joins a cloud machine. At the
first boot, cloud-init runs the install script with a join string. Nothing
connects to the VM to install osapi. Run it in a lab session, after a deploy:

```bash
just lab-session join-test "just join-test"
```

At its end, also when a step fails, the run logs the VM out of the tailnet,
deletes the VM and the seed, revokes the join token, and deletes the admission
of the VM. When a step fails, the run first shows the logs of cloud-init and of
the agent of the VM. To read more on the VM, keep it:

```bash
just lab-session join-test "just join-test -e join_test_keep=true"
```

A run that fails then keeps the VM, its tailnet node and its admission, and
tells you how to reach the VM and remove it. The VM stops 30 minutes after its
boot. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md#the-join-at-the-first-boot)
has the steps of the run, and tells why each step is necessary.

### Run the lab on a build with an extension

`just deploy` and `just bump` build osapi with `go build`, so no extension runs
in them. `just xbuild` builds osapi with `osapi xbuild` and the sample extension
`extensions/acme`, which has a part of each kind: the behavior `acme.grub`, the
gohai collector `acme.hostname`, the endpoint group `acme.greet`, the reconciler
`acme.tick` and the sink type `acme.relay`. Start `just mcp` first, then run it
in a session:

```bash
just lab-session osapi-1064 "just xbuild ubuntu-1 fedora-1"
just bump                                       # back to the go build
```

1. It runs `just bump -e build_extension=extensions/acme`, with each `-e` that
   you give, such as `-e lab_osapi_dir=<checkout>`. The build role puts the
   module in a module proxy in `.lab/xbuild`, at a version from a hash of its
   files. Then `osapi xbuild` builds darwin and linux from your checkout with
   that version.
2. `osapi cluster apply` asks the controller to sign the linux build. The first
   build of a version waits for an approval of the module. The lab owns its
   fleet, so the run approves the pending request of the sample, and of no other
   module, with the admin token of `.lab/config/osapi.yaml`. Then it applies
   again. The output names the request.
3. It calls each part, then runs `just int` on the VMs that you name. A call of
   the behavior fails the run when a host does not have the status `ok`. The run
   reads the reconciler `acme.tick` and the reconciler of the sink,
   `audit-sink-acme-relay`. A reconciler whose status is not `healthy` fails the
   run. The CLI exits 0 when a host fails, so the run reads each answer with
   `--json`.
4. It reads the denials of each VM since its start with the `denials` tool of
   the MCP server. A denial of `osapi_agent_t` or of the profile `osapi-agent`
   fails the run, and so does a VM that the tool cannot read.

The behavior reads `/etc/default/grub`, and the collector reads `/etc/hostname`.
The policy of a go build does not let the agent read them: the AppArmor profile
does not have their paths, and the SELinux module does not have their types,
`bootloader_etc_t` and `hostname_etc_t`. Thus a build whose policy has no rule
for the read of the behavior fails the run at step 3. A denial of the read of
the behavior or of the collector fails it at step 4. On openSUSE, the denials
tool finds no denial for a read that the policy refuses. Thus on openSUSE the
run does not find a refused read of the collector.

With the sample, the cluster file gives the controller the sink `acme-relay` of
the type `acme.relay`, which `lab_acme_sink` in `ansible/group_vars/all.yml`
sets. The sink starts at the next audit entry, and gets each action. It appends
each audit entry to `/var/lib/osapi/controller/acme-relay.jsonl` on
`controller-1`, as one line of JSON. Only the controller and root can read the
file. To read it, open a shell on the VM, then read the file as root:

```bash
just ssh controller-1
sudo tail -n 5 /var/lib/osapi/controller/acme-relay.jsonl
```

`osapi client audit sink list` shows the position, the backlog and the last
error of the sink. A go build has no type `acme.relay`, and a controller does
not start with a sink of a type that its build does not have. Thus `just bump`
after `just xbuild` first takes the sink out of the spec, with
`osapi client cluster update`, and waits until the controller does not have it.
Then it applies a cluster file with no sink.

A module of a directory, `--with <module>=<dir>`, has no `go.sum` hash, and the
controller signs no such build. Thus the run builds the module at a version.
Each change of the files of the sample is a new version, and a new approval.

Change the sample as its author does. In `extensions/acme`, run
`go tool osapi extension generate` and `go test ./...`. The Extension workflow
runs the same steps.

### One run at a time

Only one run can change the images and the VMs. `deploy`, `bump`, `rebuild`,
`restart`, `build`, `join-test` and `teardown` take a lock on the hub,
`~/.osapi-lab/lock`, and give it back when they end. A second run stops with the
name of the run that holds the lock: its machine, its process, its build and its
start time. Two runs at once delete each other's images (#38).

A run that stops before its end keeps the lock. The next run on the same machine
sees that the process is gone, and breaks the lock. A lock from a run on a
different machine stays. Make sure that no run is active, then break it:

```bash
just ansible-run deploy -e lab_lock_break=true
```

A run that deletes the images of a different `packer/` keeps each image that a
VM on the hub was cloned from, and each image that a bake recorded in the last
hour. Thus a deploy back to the `packer/` that the VMs ran bakes no image again.

### Read `just list`

```
VM           STATE    ADDRESS         RUN BY   AGENT   IMAGE                            OSAPI
ubuntu-1     running  192.168.64.11   launchd  active  img-ubuntu-1-136d15258d0b664a    v0.2.1-…-9f0db41f0ab1

images on the hub: img-debian-1-136d15258d0b664a, img-fedora-1-136d15258d0b664a, img-ubuntu-1-136d15258d0b664a
last linux build here:  feat/behavior-registration@9f0db41f0 (tag 9f0db41f0)
```

A VM in good condition has `STATE` `running`, `RUN BY` `launchd` and `AGENT`
`active`. Its `IMAGE` ends in a hash of `packer/`, the same for each VM but
`controller-1` and `debian-lts`. Its `OSAPI` version contains the commit of the
last build here. If the values are different, find the row in this table:

| You see                                  | It means                                       | Run             |
| ---------------------------------------- | ---------------------------------------------- | --------------- |
| `OSAPI` without the commit of the build  | the VMs run an earlier build                   | `just bump`     |
| `just bump` refuses, and names `packer/` | `packer/` changed since the image was baked    | `just deploy`   |
| `RUN BY manual`, or `STATE absent`       | launchd does not run the VM, or the VM is gone | `just deploy`   |
| `AGENT` is not `active`                  | the agent stopped; read its log on the VM      | `just ssh <vm>` |

## Make a change

The lab is a set of Ansible roles and playbooks under `ansible/`. `just` runs
them. The Packer templates are under `packer/`. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md)
tells how the parts work together. This section tells how to change them.

**Configure a VM in its image, not after it boots.** `packer/lab.pkr.hcl` builds
one image for each VM with the provisioners of Packer: `file` copies each file
in, and `shell` runs short `inline` steps. A difference between distributions is
a map in `locals`, not a `case` in a script. Then Ansible clones the VMs. The
image has no osapi and no token. The `cluster` role installs osapi on a running
VM with `osapi cluster apply`, which copies the build and writes the units, the
configs and their drop-ins. The image has the package of Tailscale, and no key
and no identity: the `tailnet` role joins each VM. The image has the drop-in
that starts the agent and the controller after the tailnet. A VM that upgrades
in place never gets a new image.

**Pull a base image if you can.** The images of Ubuntu, Debian and Fedora start
from the Tart images of Cirrus Labs. Cirrus Labs publishes no openSUSE image.
Thus `packer/bases/opensuse` has the source of a base that the hub makes: the
URL and the checksum of the official qcow2 cloud image of openSUSE, and a
cloud-init seed. The `tart_base` role downloads the image, writes it as the raw
disk of a Tart VM, and boots it one time with the seed. The seed makes the
`admin` account and stops the VM. A change to a file in that directory makes a
new base, and the images that use it bake again.

**Put behavior in a role. A playbook only lists roles.** A role is the unit that
you use again. The general roles are `packer`, `tart_vm`, `tart_base`,
`launchd`, `firewall` and `firewall_sudoers`. They know nothing about osapi.
They get their inputs as variables. Each role declares these variables with
defaults in its `defaults/main.yml`. The osapi roles (`build`, `cluster`,
`lab_vm`, `tailnet`, `client`) use the general roles. Make a new role a general
role, unless it must know about osapi.

**Make each role safe to run two times.** A task reports `changed` only when it
changed something. Thus the second run of a playbook reports `changed=0`.

**Only `ansible/inventory.yml` names machines. No committed file names them.**
If a person must give a value for a new setting, put the setting in
`inventory.example.yml` with a placeholder.

### Check a change

`just ready` formats the markdown, the justfiles, the roles and playbooks, and
the Packer templates. After it, run `just test`, which runs all the checks:

- the format of the markdown and the justfiles
- the `production` profile of ansible-lint, which parses every playbook
- the format of the Packer templates

CI runs all the checks except the format of the Packer templates. CI has no Mac
and no VMs. Thus also run the change on a lab:

| You changed        | Run                                               |
| ------------------ | ------------------------------------------------- |
| `packer/`          | `just deploy`, which bakes again                  |
| a role or playbook | `just deploy` with the target that uses it, twice |

The second run of a playbook must report `changed=0`. Then make sure that the
lab is in good condition. [Read `just list`](#read-just-list) tells how.
`just ansible-run <name> --check --diff` shows what a run will change. It
changes nothing. In the pull request, tell which recipes you ran on a hub. If
nobody ran a recipe, nobody checked it.

Do not commit a file under `.lab/` or `ansible/inventory.yml`. They hold secrets
and machine names. Git ignores them.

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

## Before you commit

Run `just ready` before you commit. It corrects what a tool can correct, such as
the format of each file:

```bash
just ready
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
- **Types.** `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `ci`,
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
- **Examples.** Add examples or screenshots that show the effect of your change.
- **Checks.** A pull request merges only when each check that branch protection
  requires passes. `.github/repos.json` names them.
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

[conventional commits]: https://www.conventionalcommits.org
[direnv]: https://direnv.net
[discussion]: https://github.com/osapi-io/osapi-lab/discussions
[go]: https://go.dev
[just]: https://just.systems
[mdformat]: https://pypi.org/project/mdformat/
[mise]: https://mise.jdx.dev
[nats cli]: https://github.com/nats-io/natscli
[osapi-mcp]: https://github.com/osapi-io/osapi-mcp
[packer]: https://developer.hashicorp.com/packer
[uv]: https://docs.astral.sh/uv/
