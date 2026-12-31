set allow-duplicate-variables

# Shared recipes are imported flat and prefixed (md-*, just-*, ansible-*).
# import? tolerates the files being absent so `just fetch` works on a fresh clone.

import? '.just/remote/md.just'

import? '.just/remote/just.just'

import? '.just/remote/ansible.just'

# No documentation site, so md formats every markdown file in the repository.
md_site_dir := ""
md_extra_excludes := "--exclude '.lab/**' --exclude '**/.venv/**'"

# Holds this Mac awake until the shell of the recipe ends, also when somebody
# kills it. A Mac that sleeps stops the run, and the run keeps the lock of the
# lab (#171). Only for a recipe with a shebang: in any other, each line has its
# own shell, so the hold ends at once. -s holds only on AC power. The
# parentheses keep caffeinate out of the jobs that `wait` waits for. A machine
# with no caffeinate runs nothing.
awake := '( command -v caffeinate > /dev/null && caffeinate -i -s -w $$ > /dev/null 2>&1 & )'

# --- Fetch ---

# List the recipes
default:
    @just --list

# Fetch shared justfiles from osapi-justfiles
#
# It clones the latest commit of main from github.com. The raw URL of a branch
# is cached for five minutes, so a run just after a merge got the old modules
# and said nothing (osapi-io/osapi-justfiles#108). raw.githubusercontent.com
# also answered 503 for more than a minute on 25 December 2026. A clone has
# neither problem. The commit goes to .just/remote/VERSION, so a build records
# what it used.
fetch:
    #!/usr/bin/env bash
    set -euo pipefail
    src=$(mktemp -d)
    trap 'rm -rf "$src"' EXIT
    for try in 1 2 3; do
        git clone -q --depth 1 https://github.com/osapi-io/osapi-justfiles "$src" && break
        [ "$try" = 3 ] && exit 1
        sleep 10
    done
    sha=$(git -C "$src" rev-parse HEAD)
    mkdir -p .just/remote
    for module in md just ansible; do
        cp "$src/$module/$module.just" .just/remote/
    done
    echo "$sha" > .just/remote/VERSION
    echo "osapi-justfiles $sha"

# --- Top-level orchestration ---

# Run all checks
test:
    just md-fmt-check
    just just-fmt-check
    just int-switch-check
    just ansible-test
    packer fmt -check packer

# Fail on a switch of osapi's integration suite in this justfile
#
# test/integration/runs.txt of osapi has the switches of each run, and just int
# gives only where the suite runs. Thus the lab runs the switches that CI runs.
int-switch-check:
    #!/usr/bin/env bash
    set -euo pipefail
    if grep -noE 'OSAPI_INTEGRATION_[A-Z_]+' justfile | grep -vE ':OSAPI_INTEGRATION_(OSAPIFILE|HOST_SHELL|TARGET|CLIENT)$'; then
        echo "the switches of the suite are in test/integration/runs.txt of osapi" >&2
        exit 1
    fi

# Format and lint before committing
ready:
    just md-fmt
    just just-fmt
    just ansible-fmt
    packer fmt packer

# --- Lab ---

# Show every VM, the image it came from and the osapi build inside it
[group('lab')]
list:
    just ansible-run list

# Bake each image that changed and replace its VM, and update the hub; targets narrow it, such as `just deploy ui` or `just deploy debian-lts`
[group('lab')]
deploy *targets:
    just _lab deploy {{ targets }}

# Put a new osapi build into the running processes, with no images, such as `just bump` or `just bump controller ubuntu-1`
[group('lab')]
bump *targets:
    just _lab bump {{ targets }}

# Bake each image again and replace each VM, also when nothing changed, such as `just rebuild debian-lts`
[group('lab')]
rebuild *targets:
    just _lab rebuild {{ targets }}

# Restart processes with no build and no copy, such as `just restart nats` or `just restart fedora-1`
[group('lab')]
restart *targets:
    just _lab restart {{ targets }}

# Stop processes and VMs, so that launchd does not start them again, such as `just stop jaeger` or `just stop fedora-1`
[group('lab')]
stop *targets:
    just _lab stop {{ targets }}

# Start what `just stop` stopped, such as `just start jaeger` or `just start fedora-1`
[group('lab')]
start *targets:
    just _lab start {{ targets }}

# Run playbooks/lab.yml in a mode on targets: nats, controller, ui (the
# controller), jaeger, hub (what the Mac itself runs, which is jaeger), vms,
# client, or a VM's name. With no target, each component and each VM. -e and --
# arguments go to Ansible.
#
# osapi cluster apply updates NATS and the controller together, with the VM that
# they run on. So a deploy or a bump of one of them is a run on that VM.
[private]
_lab mode *targets:
    #!/usr/bin/env bash
    set -euo pipefail
    {{ awake }}
    tags=() vms=() extra=()
    set -- {{ targets }}
    while [ $# -gt 0 ]; do
        t=$1
        shift
        case "$t" in
            nats | controller | ui)
                case "{{ mode }}" in
                    rebuild)
                        echo "rebuild takes VMs: just rebuild controller-1 makes a new cluster, and replaces each VM" >&2
                        exit 1
                        ;;
                    deploy | bump)
                        vms+=(controller-1) tags+=(vms)
                        continue
                        ;;
                esac
                ;;
        esac
        case "$t" in
            # -e and --extra-vars take the next word as their value.
            -e | --extra-vars)
                [ $# -gt 0 ] || { echo "$t needs a value" >&2; exit 1; }
                extra+=("$t" "$1")
                shift
                continue
                ;;
            nats | controller | jaeger | vms | client) tags+=("$t") ;;
            ui) tags+=(controller) ;;
            hub) tags+=(jaeger) ;;
            -*) extra+=("$t") ;;
            *) vms+=("$t") tags+=(vms) ;;
        esac
    done
    args=(-e lab_mode={{ mode }})
    if [ ${#vms[@]} -gt 0 ]; then args+=(-e "lab_only=$(IFS=,; echo "${vms[*]}")"); fi
    if [ ${#tags[@]} -gt 0 ]; then args+=(--tags "$(IFS=,; echo "${tags[*]}")"); fi
    just ansible-run lab "${args[@]}" ${extra[@]+"${extra[@]}"}

# Run osapi's integration suite against each VM of the lab but controller-1, or the VMs named, such as `just int ubuntu-1 fedora-1`, with the write tests that CI runs, through the CLI and through the SDK; run it in a lab-session. Two or more VMs share the clients: each VM takes one, in turn. LAB_INT_RUN names the tests to run, as go test -run does, such as TestBehaviorSmokeSuite/TestWrites/hostname_update. LAB_OSAPI names the osapi checkout (../osapi), LAB_INT_CLIENTS the clients of each VM (cli sdk), LAB_INT_DIR the directory of the logs (.lab/int), LAB_INT_TIMEOUT the minutes of each VM for all of its clients (90), and LAB_INT_BOOT_WAIT the seconds that vm-check waits for a VM to answer, as after a reboot by a test (300)
[group('lab')]
int *vms:
    #!/usr/bin/env bash
    set -uo pipefail
    {{ awake }}
    osapi="${LAB_OSAPI:-{{ justfile_directory() }}/../osapi}"
    vms="{{ vms }}"
    if [ -z "$vms" ]; then
        # Not controller-1: the write tests change the host that serves each run.
        vms=$(awk '/^lab_vms:/ {on=1; next} on && /^[^ #-]/ {on=0} on && /- name:/ && $3 != "controller-1" {print $3}' ansible/group_vars/all.yml)
    fi
    logs="${LAB_INT_DIR:-.lab/int}"
    mkdir -p "$logs"
    # A full run took 48 to 57 minutes on each VM of the lab on 30 December
    # 2026, with five VMs at the same time, because their runs share one
    # controller. A VM of osapi's go-int workflow has its own controller, and
    # takes 28 minutes. Each VM has LAB_INT_TIMEOUT minutes for all of its
    # clients, 90 by default: the longest run and half of it again. Each run
    # gets the time that is left as the timeout of go test, also the second
    # client of a VM that runs both. Thus the runs stop after LAB_INT_TIMEOUT
    # minutes, also when a test does not end. The minutes start before the
    # build. A session that waits breaks the lock of a session whose since is
    # older than lock_session_ttl, and only an ansible run writes the since.
    # Thus the recipe writes the since of its session again after the minutes
    # start, and LAB_INT_TIMEOUT stays under lock_session_ttl.
    timeout="${LAB_INT_TIMEOUT:-90}"
    ttl=$(awk '/^lock_session_ttl:/ {print $2}' ansible/roles/lock/defaults/main.yml)
    if ! [[ "$timeout" =~ ^[1-9][0-9]*$ ]] || [ "$timeout" -ge $((ttl * 60)) ]; then
        echo "LAB_INT_TIMEOUT is the minutes of each VM, under the $((ttl * 60)) of lock_session_ttl: $timeout" >&2
        exit 1
    fi
    # A test of the suite can reboot its VM. debian-lts answered over SSH again
    # 10 seconds after a reboot on 30 December 2026. vm-check waits up to five
    # minutes for each VM, so a VM that boots slower also passes.
    boot_wait="${LAB_INT_BOOT_WAIT:-300}"
    if ! [[ "$boot_wait" =~ ^[1-9][0-9]*$ ]]; then
        echo "LAB_INT_BOOT_WAIT is the seconds that vm-check waits for each VM: $boot_wait" >&2
        exit 1
    fi
    started=$(date +%s)
    deadline=$((started + timeout * 60))
    if [ -n "${LAB_SESSION:-}" ] && ! just ansible-run lock > "$logs/lock.log" 2>&1; then
        echo "the lock of session $LAB_SESSION did not get a new since: $logs/lock.log" >&2
        tail -20 "$logs/lock.log" >&2
        exit 1
    fi
    # The suite has two clients: the CLI, and the SDK, which sends each request
    # of the CLI through its typed method for the operation, as osapi's go-int
    # workflow does. One VM runs both. Two or more VMs take one each, in turn,
    # so both clients run in the time of one. LAB_INT_CLIENTS="cli sdk" runs
    # both on each VM.
    clients_of() {
        local vm i=0
        if [ -n "${LAB_INT_CLIENTS:-}" ]; then echo "$LAB_INT_CLIENTS"; return; fi
        if [ "$(wc -w <<< "$vms")" -eq 1 ]; then echo "cli sdk"; return; fi
        for vm in $vms; do
            if [ "$vm" = "$1" ]; then break; fi
            i=$((i + 1))
        done
        if [ $((i % 2)) -eq 0 ]; then echo cli; else echo sdk; fi
    }
    # A run of the lab that names no mode goes back to one server, so the output
    # tells which NATS the suite ran against.
    if ! nats=$(ssh -F .lab/ssh/config controller-1 '[ ! -e /etc/osapi-lab/nats/on ] && echo one server || echo cluster'); then
        echo "controller-1 does not answer, so the suite has no controller: just list" >&2
        exit 1
    fi
    echo "== NATS: $nats"
    # A log of an earlier run would read as a result of this one. Each client
    # of this run has a log from the start, so int_summary of osapi-mcp knows
    # a client that did not run yet from a client that this run does not have.
    for vm in $vms; do
        rm -f "$logs/$vm"-{cli,sdk}.{log,result}
        for client in $(clients_of "$vm"); do : > "$logs/$vm-$client.log"; done
    done
    # Build osapi and the suite one time before the VMs start. Each run then
    # finds both in the build cache, and a build error shows one time.
    echo "== build"
    if ! (cd "$osapi" && mise exec -- go build -o /dev/null . &&
        mise exec -- go test -tags integration -c -o /dev/null ./test/integration) > "$logs/build.log" 2>&1; then
        echo "   FAIL  $logs/build.log"
        tail -20 "$logs/build.log"
        exit 1
    fi
    # The VMs run at the same time. The clients of one VM run in sequence,
    # because they write the same host. Each run writes its result next to
    # its log. go test passes when LAB_INT_RUN matches no test, so its log
    # decides that.
    # Each run is the run deployment of test/integration/runs.txt of osapi,
    # which the Go Integration workflow runs on its VMs: just int-run sets its
    # switches, and this recipe gives only where the suite runs, which
    # int-switch-check checks.
    # OSAPI_INTEGRATION_HOST_SHELL is how the suite reaches the VM as a user
    # with passwordless sudo, as just ssh does: the report of verify reads the
    # records of the agent's policy on the VM through it.
    chain() {
        local vm=$1 client log left
        for client in $(clients_of "$vm"); do
            log="$logs/$vm-$client.log"
            # go test takes -timeout=0 as no timeout, so a run with no time left does not start.
            left=$((deadline - $(date +%s)))
            if [ "$left" -gt 0 ] && (cd "$osapi" && OSAPI_INTEGRATION_OSAPIFILE={{ justfile_directory() }}/.lab/config/osapi.yaml \
                OSAPI_INTEGRATION_HOST_SHELL="ssh -F {{ justfile_directory() }}/.lab/ssh/config $vm" \
                OSAPI_INTEGRATION_TARGET="$vm" OSAPI_INTEGRATION_CLIENT="$client" \
                GOFLAGS="-timeout=${left}s${LAB_INT_RUN:+ -run=$LAB_INT_RUN}" mise exec -- just int-run deployment) > "$log" 2>&1 &&
                ! grep -qF '[no tests to run]' "$log"; then
                echo ok > "${log%.log}.result"
            else
                [ "$left" -gt 0 ] || echo "the $timeout minutes of LAB_INT_TIMEOUT ended before this client" > "$log"
                echo fail > "${log%.log}.result"
            fi
        done
    }
    # A background job ignores SIGINT, and go test keeps a signal that it
    # starts with ignored. Thus an interrupt stops each run with SIGTERM. It
    # lists the whole tree of each chain before it sends a signal: a process
    # whose parent stops goes to init, and pgrep -P cannot find it then.
    tree() {
        local kid
        echo "$1"
        for kid in $(pgrep -P "$1"); do tree "$kid"; done
    }
    stop() {
        local pid ids all=()
        for pid in "${pids[@]}"; do
            read -ra ids <<< "$(tree "$pid" | tr '\n' ' ')"
            all+=("${ids[@]}")
        done
        kill -TERM "${all[@]}" 2>/dev/null
        exit 130
    }
    pids=()
    trap stop INT TERM
    for vm in $vms; do
        chain "$vm" &
        pids+=($!)
        echo "== $vm started ($(clients_of "$vm")): $logs/$vm-<client>.log"
    done
    wait
    failed=()
    for vm in $vms; do
        for client in $(clients_of "$vm"); do
            log="$logs/$vm-$client.log"
            if [ "$(cat "${log%.log}.result" 2>/dev/null)" = ok ]; then
                echo "   ok    $vm ($client)  $log"
            else
                echo "   FAIL  $vm ($client)  $log"
                grep -E '^\s+--- FAIL|\[no tests to run\]' "$log" 2>/dev/null | head -10
                failed+=("$vm/$client")
            fi
        done
    done
    # A suite can pass on a VM that it broke, so each VM is checked after it.
    log="$logs/vm-check.log"
    if just ansible-run vm-check -e "lab_only=$(echo $vms | tr ' ' ,)" -e "vm_check_since=$started" -e "vm_check_boot_wait=$boot_wait" > "$log" 2>&1; then
        echo "   ok    vm-check  $log"
    else
        echo "   FAIL  vm-check  $log"
        sed -n '/^fatal: /,/^PLAY RECAP/p' "$log"
        failed+=(vm-check)
    fi
    echo "took $((SECONDS / 60))m$((SECONDS % 60))s, NATS: $nats"
    if [ ${#failed[@]} -gt 0 ]; then
        echo "failed: ${failed[*]}"
        exit 1
    fi

# Build osapi with osapi xbuild and the sample extension extensions/acme for each OS of the lab, put it on each VM with the apply, call each part, then run the suite on the VMs named, as `just int` does, and the denials tool of osapi-mcp on each VM, such as `just xbuild ubuntu-1 fedora-1`; run it in a lab-session, with `just mcp` running. The run approves the module of the sample, so that the controller signs the build. -e arguments go to `just bump`. A `just bump` after it puts the go build back
[group('lab')]
xbuild *args:
    #!/usr/bin/env bash
    set -uo pipefail
    {{ awake }}
    bump=() vms=()
    set -- {{ args }}
    while [ $# -gt 0 ]; do
        case "$1" in
            -e | --extra-vars) bump+=("$1" "${2:?$1 needs a value}") && shift ;;
            -*) bump+=("$1") ;;
            *) vms+=("$1") ;;
        esac
        shift
    done
    since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    just bump -e build_extension=extensions/acme ${bump[@]+"${bump[@]}"} || exit 1
    osapi=(.lab/bin/osapi -f .lab/config/osapi.yaml)
    failed=()
    # The suite does not call the parts of the sample, so the run calls each
    # one: the denials tool then reads the reads of the behavior too.
    for call in "client extension list" "client acme.greet list"; do
        echo "== osapi $call"
        read -ra args <<< "$call"
        "${osapi[@]}" "${args[@]}" || failed+=("$call")
    done
    # The CLI exits 0 when a host fails, because it prints the row of the host.
    # Thus the run reads the answer of the behavior and of the reconciler with
    # --json, and fails the call on a host or a status that is not ok.
    echo "== osapi client node acme.grub get --target _all --json"
    out=$("${osapi[@]}" client node acme.grub get --target _all --json)
    jaq -r '(.results[]? | "  \(.hostname)  \(.status)  \(.error // "")"),
        (.error // empty | "  error: \(.)")' <<< "$out" 2>/dev/null
    jaq -e '(.results | length > 0) and all(.results[]; .status == "ok")' <<< "$out" > /dev/null 2>&1 ||
        failed+=(acme.grub)
    # audit-sink-acme-relay is the reconciler of the sink acme-relay of the type
    # acme.relay. A batch that the type did not write makes it not healthy.
    for name in acme.tick audit-sink-acme-relay; do
        echo "== osapi client reconciler get --name $name --json"
        out=$("${osapi[@]}" client reconciler get --name "$name" --json)
        jaq -r 'if .error then "  error: \(.error)"
            else "  \(.name)  \(.status)  \(.last_error // "")" end' <<< "$out" 2>/dev/null
        jaq -e '.status == "healthy"' <<< "$out" > /dev/null 2>&1 || failed+=("$name")
    done
    just int ${vms[@]+"${vms[@]}"} || failed+=(int)
    # The tool of osapi-mcp reads ausearch and journalctl -k on each VM. A
    # denial of the domain or the profile of osapi fails the run, as in osapi's
    # Go Integration. A VM that the tool cannot read fails it too.
    echo "== denials since $since"
    mcp=http://127.0.0.1:8765/mcp
    hdr=(-H 'Content-Type: application/json' -H 'Accept: application/json, text/event-stream')
    sid=$(curl -sf -m 10 -D - -o /dev/null "${hdr[@]}" "$mcp" \
        -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"just-xbuild","version":"0"}}}' |
        awk -F': ' 'tolower($1) == "mcp-session-id" {print $2}' | tr -d '\r')
    if [ -z "$sid" ]; then
        echo "   FAIL  the MCP server does not answer at $mcp: just mcp"
        failed+=(denials)
    else
        curl -sf -m 10 -o /dev/null "${hdr[@]}" -H "Mcp-Session-Id: $sid" "$mcp" -d '{"jsonrpc":"2.0","method":"notifications/initialized"}'
        out=$(curl -sf -m 300 "${hdr[@]}" -H "Mcp-Session-Id: $sid" "$mcp" \
            -d '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"denials","arguments":{"since":"'"$since"'"}}}' |
            sed -n 's/^data: //p' | jaq -c '.result.structuredContent')
        jaq -r '.vms[] | .vm as $vm | (.error // empty | "   \($vm)  error: \(.)"),
            (.denials[] | "   \($vm)  \(.kind)  \(.source)  \(.target)  \(.class) \(.permissions)  x\(.count)  \(.command // "")")' <<< "$out" 2>/dev/null
        if jaq -e '(.vms | length > 0) and
            ([.vms[] | select(.error), (.denials[] | select(.source | test("osapi")))] | length == 0)' <<< "$out" > /dev/null 2>&1; then
            echo "   ok    no denial of osapi on $(jaq -r '[.vms[].vm] | join(" ")' <<< "$out")"
        else
            echo "   FAIL  a denial of osapi, or a VM that the tool did not read"
            failed+=(denials)
        fi
    fi
    if [ ${#failed[@]} -gt 0 ]; then
        echo "failed: ${failed[*]}"
        exit 1
    fi

# Join a new VM at its first boot with cloud-init and the install script, as osapi's guide joins a cloud machine, then remove it; run it in a lab-session after a deploy, such as `just join-test -e join_test_keep=true`
[group('lab')]
join-test *args:
    just ansible-run join-test {{ args }}

# Remove the lab from the hub; keeps the images and .lab
[group('lab')]
teardown:
    just ansible-run teardown

# Build osapi from your checkout into .lab/bin, for darwin and linux
[group('lab')]
build:
    just ansible-run build

# Show the recent logs: nats and controller, or the ones named, such as `just logs jaeger vm-ubuntu-1`
[group('lab')]
logs *names:
    just ansible-run logs {{ if names == "" { "" } else { "-e lab_logs=" + replace(names, " ", ",") } }}

# Run the nats CLI on the NATS of the lab, as the user of the controller, such as `just nats stream info osapi-JOBS`
[group('lab')]
nats *args:
    #!/usr/bin/env bash
    # The credentials come over SSH, and stay on this machine only while the
    # command runs. The ports are those of one server and of the cluster.
    set -euo pipefail
    creds=$(mktemp)
    trap 'rm -f "$creds"' EXIT
    ssh -F .lab/ssh/config controller-1 sudo cat /var/lib/osapi/controller/nats-auth/controller.creds > "$creds"
    host=$(ssh -F .lab/ssh/config -G controller-1 | awk '$1 == "hostname" {print $2}')
    NATS_URL="tls://$host:4222,tls://$host:4232,tls://$host:4242" NATS_CREDS="$creds" nats {{ args }}

# Hold the lab for a session, such as `just lock osapi-1139`: wait while another run or session holds it. Each recipe that runs with LAB_SESSION=<name> keeps it, and only `just unlock <name>` gives it back
[group('lab')]
lock name *args:
    #!/usr/bin/env bash
    set -uo pipefail
    {{ awake }}
    log=$(mktemp -t lab-lock)
    trap 'rm -f "$log"' EXIT
    until LAB_SESSION={{ quote(name) }} just ansible-run lock {{ args }} > "$log" 2>&1; do
        grep -q 'holds the lock' "$log" || { cat "$log"; exit 1; }
        echo "the lab is held; waiting"
        sleep 30
    done
    echo "the lab is held by session "{{ quote(name) }}": run its recipes with LAB_SESSION="{{ quote(name) }}", then just unlock "{{ quote(name) }}

# Give back the lab that `just lock <name>` held
[group('lab')]
unlock name *args:
    LAB_SESSION={{ quote(name) }} just ansible-run unlock -e lab_session_release=true {{ args }}

# Hold the lab for one command and give it back after, also when it fails, such as `just lab-session osapi-1139 "just deploy && go test ./..."`
[group('lab')]
lab-session name cmd:
    #!/usr/bin/env bash
    set -uo pipefail
    {{ awake }}
    just lock {{ quote(name) }} || exit 1
    # A command, such as ssh, can leave stdin, stdout and stderr non-blocking.
    # Ansible refuses each one, and the session would keep the lab.
    trap 'just unlock {{ quote(name) }} < /dev/null 2>&1 | cat' EXIT
    LAB_SESSION={{ quote(name) }} bash -c {{ quote(cmd) }}

# Install osapi-mcp, admit it through the firewall, and run it under launchd on this machine; tell when a peer cannot reach it
[group('lab')]
mcp:
    just ansible-run mcp

# Let `just mcp` admit each new build through the firewall with no password: writes /etc/sudoers.d/osapi-lab-firewall, and asks for the sudo password
[group('lab')]
firewall-sudoers:
    just ansible-run firewall-sudoers -K

# Stop the MCP server of the lab on this machine
[group('lab')]
mcp-stop:
    just ansible-run mcp -e mcp_server_stop=true

[group('lab')]
ssh vm:
    just ansible-run client > /dev/null
    ssh -F .lab/ssh/config {{ vm }}
