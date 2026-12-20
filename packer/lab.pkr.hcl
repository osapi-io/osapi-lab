packer {
  required_plugins {
    tart = {
      version = "= 1.21.0"
      source  = "github.com/cirruslabs/tart"
    }
  }
}

# One image is the whole of one VM: the osapi build, its config with a join
# string, its hostname and each package that the lab needs. The agent joins at
# its first boot, as a host of an operator does: the token admits it, and the
# controller gives it its NATS user. Nothing configures a VM after it boots.
# The lab_images role of ansible/ runs one build for each VM and passes each
# variable; the join string comes in PKR_VAR_join, so it is in no argument
# list and no log.

variable "vm" {
  type        = string
  description = "The VM, as the inventory names it, such as ubuntu-1. It is the hostname and names the image img-<vm>-<image_tag>."
}

variable "distro" {
  type        = string
  description = "The distribution of the VM: ubuntu, debian, fedora or opensuse."
  validation {
    condition     = contains(["ubuntu", "debian", "fedora", "opensuse"], var.distro)
    error_message = "The distro must be ubuntu, debian, fedora or opensuse."
  }
}

variable "base_image" {
  type        = string
  description = "The local Tart image to build on, for a distro with a directory under bases/. The tart_base role makes it on the hub. Empty for a distro that pulls its image from base_images."
  default     = ""
}

variable "image_tag" {
  type        = string
  description = "The tag of the osapi build (short commit, -dirty for uncommitted changes)."
}

variable "revision" {
  type        = string
  description = "The full revision of the osapi build, which the image records."
}

variable "osapi_binary" {
  type        = string
  description = "The osapi linux build on the hub, which the image installs."
}

variable "ssh_pubkey" {
  type        = string
  description = "The lab's SSH public key, so `just ssh` reaches the VM."
}

variable "join" {
  type        = string
  sensitive   = true
  description = "The VM's join string: a token that admits one agent, the NATS server and its pinned certificate."
}

variable "nats_host" {
  type        = string
  description = "The address of the hub on the network of the VMs: the gateway of tart's shared network. The lab_images role passes lab_vm_gateway."
}

variable "nats_port" {
  type        = number
  description = "The NATS port of the hub."
  default     = 4222
}

variable "hub_name" {
  type        = string
  description = "The name in the hub's certificate, which each VM checks when it sends traces."
}

variable "tracing_port" {
  type        = number
  description = "The OTLP port of the hub's tracing."
  default     = 4317
}

locals {
  base_images = {
    ubuntu = "ghcr.io/cirruslabs/ubuntu:24.04"
    debian = "ghcr.io/cirruslabs/debian:trixie"
    fedora = "ghcr.io/cirruslabs/fedora:42"
    # Cirrus Labs publishes no openSUSE image. The hub makes one from
    # openSUSE's own cloud image: bases/opensuse has the source and the seed
    # of its first boot, and the lab_images role passes its name in base_image.
    opensuse = var.base_image
  }

  # The packages that osapi's behaviors run, so the lab can test them:
  # - Docker, for the container behaviors: docker.io on Ubuntu and Debian,
  #   moby-engine on Fedora, docker on openSUSE. Each has the daemon and the
  #   CLI. The agent runs as osapi with no root group: the root broker runs
  #   docker for it, so no user joins the docker group.
  # - chrony, for the ntp behavior, which runs chronyc. On Ubuntu and Debian
  #   it replaces systemd-timesyncd.
  # - the tools of the security module: apparmor-utils on Ubuntu and Debian, and
  #   policycoreutils on Fedora and openSUSE, which needs getenforce.
  # - no unattended-upgrades on Ubuntu and Debian. A VM gets its packages when
  #   the image is baked, and unattended-upgrades holds the dpkg lock after
  #   boot, so the package write examples fail with exit status 100.
  # - no /var/tmp/zypp.tmp from the openSUSE image: it has no SELinux label, and each download keeps that.
  # The agent reports a behavior's program that the image lacks as
  # missing_programs, and the integration test TestPrograms fails on it.
  install_packages = {
    ubuntu   = ["apt-get update -q", "DEBIAN_FRONTEND=noninteractive apt-get install -y -q docker.io chrony apparmor-utils", "DEBIAN_FRONTEND=noninteractive apt-get purge -y -q unattended-upgrades"]
    debian   = ["apt-get update -q", "DEBIAN_FRONTEND=noninteractive apt-get install -y -q docker.io chrony apparmor-utils", "DEBIAN_FRONTEND=noninteractive apt-get purge -y -q unattended-upgrades"]
    fedora   = ["dnf install -y -q moby-engine chrony policycoreutils"]
    opensuse = ["rm -rf /var/tmp/zypp.tmp", "zypper --non-interactive --quiet install --no-recommends docker chrony policycoreutils"]
  }

  # Tailscale, from the repository of Tailscale for each distribution. The image
  # has only the package: the tailnet role of ansible/ joins each clone, and the
  # auth key is never in an image.
  install_tailscale = {
    ubuntu = [
      "curl -fsSL -o /usr/share/keyrings/tailscale-archive-keyring.gpg https://pkgs.tailscale.com/stable/ubuntu/noble.noarmor.gpg",
      "curl -fsSL -o /etc/apt/sources.list.d/tailscale.list https://pkgs.tailscale.com/stable/ubuntu/noble.tailscale-keyring.list",
      "apt-get update -q",
      "DEBIAN_FRONTEND=noninteractive apt-get install -y -q tailscale",
    ]
    debian = [
      "curl -fsSL -o /usr/share/keyrings/tailscale-archive-keyring.gpg https://pkgs.tailscale.com/stable/debian/trixie.noarmor.gpg",
      "curl -fsSL -o /etc/apt/sources.list.d/tailscale.list https://pkgs.tailscale.com/stable/debian/trixie.tailscale-keyring.list",
      "apt-get update -q",
      "DEBIAN_FRONTEND=noninteractive apt-get install -y -q tailscale",
    ]
    fedora = [
      "curl -fsSL -o /etc/yum.repos.d/tailscale.repo https://pkgs.tailscale.com/stable/fedora/tailscale.repo",
      "dnf install -y -q tailscale",
    ]
    opensuse = [
      "zypper --non-interactive addrepo --gpgcheck --refresh https://pkgs.tailscale.com/stable/opensuse/leap/16.0/tailscale.repo",
      "zypper --non-interactive --gpg-auto-import-keys refresh tailscale-stable",
      "zypper --non-interactive --quiet install tailscale",
    ]
  }

  # Fedora and openSUSE have no provider of their own, so their agents run the
  # generic Linux providers with IGNORE_LINUX and show what osapi skips.
  ignore_linux_dropin = [
    "install -d -m 0755 /etc/systemd/system/osapi-agent.service.d",
    "install -m 0644 /tmp/lab/agent-dropin.conf /etc/systemd/system/osapi-agent.service.d/lab.conf",
  ]
  agent_dropin = {
    ubuntu   = []
    debian   = []
    fedora   = local.ignore_linux_dropin
    opensuse = local.ignore_linux_dropin
  }

  # The security module that the distribution turns on by default, enforcing
  # from the first boot. lab_vms in ansible/group_vars/all.yml declares it for
  # each VM, and the vm_check role checks it.
  apparmor = ["systemctl enable apparmor.service"]
  selinux  = ["sed -i 's/^SELINUX=.*/SELINUX=enforcing/' /etc/selinux/config"]
  # The image of Fedora ships /boot/lost+found with no SELinux label, and / with
  # mode 0775. The filesystem package of Fedora gives / the mode 0555.
  security_module = {
    ubuntu   = local.apparmor
    debian   = local.apparmor
    fedora   = concat(local.selinux, ["restorecon -i /boot/lost+found", "chmod 0555 /"])
    opensuse = local.selinux
  }

  image = "img-${var.vm}-${var.image_tag}"

  agent_config = templatefile("${path.root}/agent.yaml.pkrtpl.hcl", {
    hostname     = var.vm
    distro       = var.distro
    nats_host    = var.nats_host
    nats_port    = var.nats_port
    tracing_port = var.tracing_port
    hub_name     = var.hub_name
    join         = var.join
  })
}

source "tart-cli" "vm" {
  vm_base_name = local.base_images[var.distro]
  vm_name      = local.image
  cpu_count    = 2
  memory_gb    = 2
  disk_size_gb = 20
  headless     = true
  # The Cirrus Labs Linux images ship with this account, and the seed of a
  # base under bases/ makes it.
  ssh_username = "admin"
  ssh_password = "admin"
  ssh_timeout  = "180s"
}

build {
  sources = ["source.tart-cli.vm"]

  provisioner "shell" {
    inline = ["mkdir -p /tmp/lab"]
  }

  provisioner "file" {
    source      = var.osapi_binary
    destination = "/tmp/lab/osapi"
  }

  provisioner "file" {
    content     = local.agent_config
    destination = "/tmp/lab/osapi.yaml"
  }

  provisioner "file" {
    content     = "${var.ssh_pubkey}\n"
    destination = "/tmp/lab/authorized_keys"
  }

  provisioner "file" {
    content     = "[Service]\nEnvironment=IGNORE_LINUX=1\n"
    destination = "/tmp/lab/agent-dropin.conf"
  }

  # The agent dials NATS by its name on the tailnet. An agent that starts first
  # connects through the hub, and that connection stops when Tailscale gets the
  # route.
  provisioner "file" {
    content     = "[Unit]\nWants=tailscale-online.target\nAfter=tailscale-online.target\n"
    destination = "/tmp/lab/tailnet.conf"
  }

  provisioner "file" {
    content     = "image=${local.image}\nrevision=${var.revision}\nbuilt=${timestamp()}\n"
    destination = "/tmp/lab/image"
  }

  provisioner "shell" {
    execute_command = "echo admin | sudo -S env {{ .Vars }} sh -eu '{{ .Path }}'"
    inline = concat(
      [
        # The lab's key, so Ansible's client role and `just ssh` reach the VM
        # without a password, and sudo with no password for the admin user.
        "install -d -m 0700 -o admin -g admin /home/admin/.ssh",
        "install -m 0600 -o admin -g admin /tmp/lab/authorized_keys /home/admin/.ssh/authorized_keys",
        "echo 'admin ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/admin",
        "chmod 0440 /etc/sudoers.d/admin",
        "hostnamectl set-hostname ${var.vm}",
      ],
      local.install_packages[var.distro],
      local.install_tailscale[var.distro],
      local.security_module[var.distro],
      [
        "systemctl enable docker.service",
        "systemctl enable chronyd.service || systemctl enable chrony.service",
        # The packages of Ubuntu and Debian start the daemon, which makes the
        # identity of the machine. Each clone must make its own.
        "systemctl enable tailscaled.service",
        "systemctl stop tailscaled.service",
        "rm -rf /var/lib/tailscale",
        "install -d -m 0755 /etc/systemd/system/osapi-agent.service.d",
        "install -m 0644 /tmp/lab/tailnet.conf /etc/systemd/system/osapi-agent.service.d/tailnet.conf",
        "install -d -m 0755 /etc/osapi /etc/osapi-lab",
        "install -m 0755 /tmp/lab/osapi /usr/local/bin/osapi",
        "install -m 0600 /tmp/lab/osapi.yaml /etc/osapi/osapi.yaml",
        "install -m 0644 /tmp/lab/image /etc/osapi-lab/image",
        # A config that osapi refuses fails the build, not the boot of a VM.
        "! /usr/local/bin/osapi -f /etc/osapi/osapi.yaml client health liveness 2>&1 | grep -q 'invalid config'",
      ],
      local.agent_dropin[var.distro],
      [
        # The image has no agent unit. The lab_agent role installs the agent
        # with osapi install --agent on each run that reaches the VM: the
        # osapi user, the broker and the rescue units, as on a host.
        "systemctl daemon-reload",
        "rm -rf /tmp/lab",
        # Every clone of this image must get its own machine ID, which osapi
        # uses as the agent's identity. An empty file makes systemd generate
        # one on first boot.
        ": > /etc/machine-id",
        "rm -f /var/lib/dbus/machine-id",
      ],
    )
  }
}
