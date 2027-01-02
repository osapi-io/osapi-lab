# AGENTS.md

Test: `just test` | Before you commit: `just ready`

Read [CONTRIBUTING.md](CONTRIBUTING.md) first. It gives:

- the prerequisites and the setup
- the code style and the test conventions
- the pull request workflow

These rules apply to agents and to people. This file has only the rules that are
specific to agents. They apply to each coding agent.

## Run tools

Run tools through `mise`, not from your path:

```bash
mise exec -- just test
```

`mise` is active in the shell of a person. It supplies the versions that
`.mise.toml` declares. The shell of an agent does not activate `mise`. Thus a
bare `just` runs the version that is installed globally. That version is usually
older.

The symptom is a check that fails here but passes in CI, on a file that nobody
changed. If this occurs, find the version that ran. Do this before you accept
the failure as real.

## Recipes and Ansible

`just` with no arguments lists each recipe with its description. The list comes
from the justfile, so it is correct when a page is not. CONTRIBUTING tells when
to use each recipe.

Run Ansible only through `just`. Do not run `ansible-playbook` from the path.
The recipes run Ansible through `uv`, so the version is the one that
`ansible/uv.lock` pins.

## The MCP server

When [osapi-mcp](https://github.com/osapi-io/osapi-mcp) runs, use its tools in
place of recipes and text output. These tools read: `lab_status`, `int_summary`,
`run_status`, `denials` and `pr_status`. These tools act: `lab_session` takes
and gives back the lab, `bump` and `int` start the recipe, and `vm_exec` runs
one command on a VM. Only a process of the machine of the server can use a tool
that acts, and each caller that `lab_mcp_acting` of `inventory.yml` names. When
a workflow of the lab is slow, or when you run commands because no tool does the
work, record it with its `feedback` tool. CONTRIBUTING tells how to connect.

`teardown` only asks to remove the lab. It runs after a person that
`lab_mcp_owners` names calls `approve`. The list is empty by default, and then
the server refuses the request. Never call `approve`: it is for a person.

`just firewall-sudoers` changes the sudo rules of this machine, and asks for the
sudo password. Give it to the person to run. When `just mcp` says that sudo
refused the admit, tell the person, and do not run `socketfilterfw` yourself.

## The lab is real machines

Start with a recipe that CONTRIBUTING marks as one that changes nothing. If a
recipe asks for the sudo password of the hub, give that recipe to the person to
run. Do not try to bypass the prompt.

## Never print secrets

Do not cat the files in `.lab/secrets/`, `.lab/ssh/` and `.lab/config/`. Do not
copy them into output, issues or pull requests. They hold an admin token and the
SSH key of the VMs.

Before you commit, make sure that no committed file holds a hostname, a tailnet
address or a home path. Only `ansible/inventory.yml` holds machine names, and
git ignores that file.

## Where the rules come from

[CONTRIBUTING.md](CONTRIBUTING.md#before-you-start) names the design pages. If a
rule here and a design page do not agree, obey the design page. Say that they do
not agree. Do not use the code to decide.

The decisions of the organization are ADRs in
[adr/ of specs](https://github.com/osapi-io/specs/tree/main/adr). Read the ADRs
of an area before you change or review it. An accepted ADR is settled. If you do
not agree with it, write a note that proposes a new ADR.

Build each concept one way everywhere. A change deletes what it makes
unnecessary, in the same change.
[Design](https://github.com/osapi-io/specs/blob/main/CONSTITUTION.md#design) in
the constitution has the rules.

## Track work in issues

Work that you agree to do later is an issue in the repository where the change
goes. A problem that you find during a different change is also an issue. Open
the issue when you agree to the work or find the problem. Before you open it,
look for an issue that has the work.

An independent agent checks your findings before you open the issue or start the
work. Use a new agent, not a fork, because a fork has your context. Give it the
goal, the files and your list. Do not give it your reasons. The agent finds what
the list does not have or has incorrectly. It measures each claim with a
command. Decide which of its findings are valid. Change the list. Send the list
to the agent again for a review. Stop when the agent approves the list, or after
three rounds. Then open the issue or start the work. Write the rounds of the
check in the body of the issue or of the pull request. Write each finding that
is still open there too. A finding of a reviewer does not need this check,
because the reviewer is an independent agent.

Your task list, your memory and the text of the session are not records. They
stop when the session stops, and nobody else can read them. Use a task list only
for the steps of the change that you do now. Each item that is not done when the
change merges becomes an issue, or you delete it.
[Tracking](https://github.com/osapi-io/specs/blob/main/CONSTITUTION.md#tracking)
has the rule.

## Commit trailer

When an agent writes a commit, end the commit message with a trailer that names
the agent. Use the trailer that the documentation of the agent gives.

## Design pages

**The design is in the design pages.** Write or change the page in
[osapi-io/specs](https://github.com/osapi-io/specs) before you build. If the
build shows that the page is wrong, correct the page. A design page in this
repository becomes incorrect when the code changes. No check finds the
difference.
