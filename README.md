<p align="center">
  <picture>
    <source srcset="asset/logo-dark.svg" media="(prefers-color-scheme: dark)">
    <source srcset="asset/logo-light.svg" media="(prefers-color-scheme: light)">
    <img src="asset/logo-dark.svg" alt="osapi-lab" width="496">
  </picture>
</p>

<p align="center">A small fleet of real machines to run osapi on.</p>

<p align="center">
  <a href="https://github.com/osapi-io/osapi-lab/actions/workflows/ansible-lint.yml"><img alt="ansible lint" src="https://img.shields.io/github/actions/workflow/status/osapi-io/osapi-lab/ansible-lint.yml?branch=main&style=for-the-badge&label=ansible%20lint"></a>
  <a href="LICENSE"><img alt="license" src="https://img.shields.io/badge/license-MIT-brightgreen.svg?style=for-the-badge"></a>
  <a href="https://conventionalcommits.org"><img alt="conventional commits" src="https://img.shields.io/badge/Conventional%20Commits-1.0.0-yellow.svg?style=for-the-badge"></a>
  <a href="https://just.systems"><img alt="built with just" src="https://img.shields.io/badge/Built_with-Just-black?style=for-the-badge&logo=just&logoColor=white"></a>
  <img alt="github commit activity" src="https://img.shields.io/github/commit-activity/m/osapi-io/osapi-lab?style=for-the-badge">
</p>

<p align="center">
<b>One Mac, some Linux VMs, and your osapi branch on all of them.</b>
</p>

<p align="center">
Ansible builds your osapi checkout. Packer bakes one Tart image for each VM, with each package. Ansible clones the VMs
from these images. Then one call of `osapi cluster apply` installs osapi on all of
them, as an operator does. You do all of it from your own machine.
</p>

## 🚀 Usage

A Mac is the hub. The hub runs Tart VMs and Jaeger. The VM `controller-1` runs
the NATS server, the controller and an agent of osapi. There is one more VM for
each Linux distribution, which runs only an agent. Your machine builds osapi and
controls all the other machines over SSH. The hub does not need a checkout of
this repository.

```
        your machine                          Mac (hub)
   ┌──────────────────────┐          ┌───────────────────────────┐
   │ Ansible, osapi client│─────────►│ Tart, Packer, Jaeger :4317│
   └──────────┬───────────┘          └─────────────▲─────────────┘
              │ the API :8080                      │ traces
    ┌─────────▼─────────────────────────────────────────────────────────┐
    │ controller-1  ubuntu-1  debian-1  fedora-1  opensuse-1  debian-lts│  Tart VMs, one agent each
    └───────────────────────────────────────────────────────────────────┘
      NATS :4222 and the controller on controller-1
```

Each machine is on one Tailscale network, the tailnet. A VM is there as
`osapi-lab-<vm>`, and all the connections of the diagram use these names.

### Set up the tailnet

An admin of the tailnet does these steps one time, before the first deploy:

1. In Access controls, add the tag to the policy file:
   `"tagOwners": {"tag:osapi-lab": ["autogroup:admin"]}`.

2. Look at the grants of the policy file. `tag:osapi-lab` must reach
   `tag:osapi-lab` on each port, and the ports 4317 and 16686 of the hub: the
   VMs send traces to Jaeger, and the controller reads them. Your machine and
   the hub must reach `tag:osapi-lab`. The default grant permits all of this.

3. In DNS, turn on MagicDNS and HTTPS certificates. `controller-1` gets its
   certificate with `tailscale cert`.

4. In Settings, then Keys, generate an auth key. Make it reusable and ephemeral,
   with the tag `tag:osapi-lab` and the longest expiration, 90 days.

5. Copy the key. Then write it to its file, in the checkout on your machine:

   ```bash
   (umask 077; mkdir -p .lab/secrets; pbpaste > .lab/secrets/tailscale_auth_key)
   chmod 600 .lab/secrets/tailscale_auth_key
   ```

`just deploy` stops before it builds when this file is missing or empty. When
the key expires, do steps 4 and 5 again. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md#set-up-the-tailnet)
has the grants for a tailnet with other machines, and the reason for each step.

### Run it

To run the lab, see [Run the lab](CONTRIBUTING.md#run-the-lab). To give agents
typed tools for the lab, see
[Drive the lab from an agent](CONTRIBUTING.md#drive-the-lab-from-an-agent). The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md)
tells how the lab works and why it has this design.

### Join a VM at its first boot

`just join-test` joins a new VM as osapi's guide joins a cloud machine. At the
first boot, cloud-init runs the install script with a join string. Nothing
connects to the VM to install osapi. Run it in a lab session, after a deploy:

```bash
just lab-session join-test "just join-test"
```

The run does these steps:

1. It clones the VM `lab-join-test` from the image of `ubuntu-1` of the last
   build.
2. It boots the VM one time. It removes
   `/etc/cloud/cloud.cfg.d/99_cirruslabs.cfg`, which sets
   `datasource_list: [None]`, so that cloud-init reads a seed. It runs
   `cloud-init clean --machine-id`, and stops the VM.
3. It makes a join token on `controller-1`, with one use, 15 minutes and the
   label `group=join-test`.
4. It boots the VM with a NoCloud seed: the cloud-config of the guide, the linux
   build and `install.sh` of your osapi checkout. The install script reads the
   build from the seed through `OSAPI_INSTALL_TEST_URL=file://`, not from
   GitHub.
5. It joins the VM to the tailnet over SSH, as each VM of the lab joins. The
   auth key is not in the user data.
6. It waits until the agent of the VM is `Ready`, with the hostname `join-test`
   and the label of the token.

Then the run revokes the admission of the agent, logs the VM out of the tailnet,
and deletes the VM and the seed. It does these steps also when a step before
them fails. The
[design page](https://github.com/osapi-io/specs/blob/main/components/osapi-lab/README.md#the-join-at-the-first-boot)
tells why each step is necessary.

## 🤝 Contributing

The [Contributing](CONTRIBUTING.md) guide tells how to run the lab, and how to
make and check a change to it.

## 📄 License

The [MIT] License.

[mit]: LICENSE
