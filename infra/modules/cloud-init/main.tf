locals {
  iap_range      = "35.235.240.0/20"
  tailnet_range  = "100.64.0.0/10"
  admin_user     = "iss-admin"
  ssh_public_key = endswith(var.config.access.ssh_public_key, ".pub") ? trimspace(file(pathexpand(var.config.access.ssh_public_key))) : ""
  iap_users      = { gcp = ["*@${local.iap_range}"], aws = [], azure = [] }
  prefix         = var.config.project.name_prefix
  ts             = var.config.tailscale

  sshd_common = [
    "PasswordAuthentication no",
    "KbdInteractiveAuthentication no",
    "PermitRootLogin no",
    "AllowAgentForwarding no",
    "X11Forwarding no",
  ]

  bastion_sshd = {
    for c, b in var.bastion_specs : c => join("\n", concat(["Port ${var.config.access.ssh_port}"], local.sshd_common, [
      "MaxAuthTries 3",
      "LoginGraceTime 20",
      "AllowTcpForwarding local",
      "AllowStreamLocalForwarding no",
      "PermitTunnel no",
      "GatewayPorts no",
      "AllowUsers ${join(" ", concat(
        b.ssh ? ["jump"] : [],
        ["${local.admin_user}@${local.tailnet_range}"],
        b.ssh ? [for a in var.config.access.admin_cidrs : "${local.admin_user}@${a}"] : [],
        local.iap_users[c],
      ))}",
      "",
    ]))
  }

  vm_sshd = {
    for k, s in var.vm_specs : k => join("\n", concat(local.sshd_common, [
      "AllowUsers ${join(" ", concat(
        ["${local.admin_user}@${local.tailnet_range}"],
        can(var.bastion_specs[s.cloud]) ? ["${local.admin_user}@${var.bastion_specs[s.cloud].ip}"] : [],
        local.iap_users[s.cloud],
      ))}",
      "",
    ]))
  }

  jump_key_options = {
    for c in keys(var.bastion_specs) : c => join(",", concat(
      ["restrict", "port-forwarding"],
      [for k in sort(keys(var.vm_specs)) : "permitopen=\"${var.vm_specs[k].ip}:22\"" if var.vm_specs[k].cloud == c],
      [for k in sort(keys(var.vm_specs)) : "permitopen=\"${var.vm_specs[k].ip}:6443\"" if var.vm_specs[k].cloud == c && var.vm_specs[k].role == "server"],
      ["command=\"/bin/false\""],
    ))
  }

  routes = {
    for c in keys(var.bastion_specs) : c => join(",", lookup(var.routes, c, []))
  }

  cloud_env = {
    gcp   = ["ISS_PROJECT=${var.config.project.id}", "ISS_SECRET=${local.ts.gcp_secret}"]
    aws   = ["ISS_REGION=${var.locations.aws.region}", "ISS_PARAMETER=${local.ts.aws_parameter}", "ISS_AWS=/snap/bin/aws"]
    azure = concat(["ISS_VAULT=${coalesce(var.azure_vault, "-")}", "ISS_SECRET=${local.ts.azure_secret}"], var.azure_client_id != null ? ["ISS_CLIENT_ID=${var.azure_client_id}"] : [])
  }

  tailscale_env = {
    for c in keys(var.bastion_specs) : c => join("\n", concat(
      [
        "ISS_CLOUD=${c}",
        "ISS_ROUTES=${local.routes[c]}",
        "ISS_TAG=${local.ts.tag}",
        "ISS_HOSTNAME=${local.prefix}-${c}-router",
      ],
      local.cloud_env[c],
      [""],
    ))
  }

  tailscale_install = "for i in $(seq 10); do { ${join(" && ", [
    ". /etc/os-release",
    "c=$VERSION_CODENAME",
    "{ curl -fsSIo /dev/null https://pkgs.tailscale.com/stable/ubuntu/$c.noarmor.gpg || c=noble; }",
    "curl -fsSLo /usr/share/keyrings/tailscale-archive-keyring.gpg https://pkgs.tailscale.com/stable/ubuntu/$c.noarmor.gpg",
    "curl -fsSLo /etc/apt/sources.list.d/tailscale.list https://pkgs.tailscale.com/stable/ubuntu/$c.tailscale-keyring.list",
    "apt-get -o DPkg::Lock::Timeout=600 update",
    "DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 install -y tailscale iptables",
    "sed -i '/^PORT=/d' /etc/default/tailscaled",
    "echo PORT=${local.ts.udp_port} >> /etc/default/tailscaled",
    "systemctl enable tailscaled",
    "systemctl restart tailscaled",
  ])}; } && break; sleep 30; done"

  mss_clamp = join("\n", [
    "#!/bin/sh",
    "set -e",
    "for d in -o -i; do",
    "  iptables -t mangle -C FORWARD $d tailscale0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu 2>/dev/null || iptables -t mangle -A FORWARD $d tailscale0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu",
    "done",
    "",
  ])

  admin_account = {
    name                = local.admin_user
    shell               = "/bin/bash"
    lock_passwd         = true
    sudo                = "ALL=(ALL) NOPASSWD:ALL"
    ssh_authorized_keys = [local.ssh_public_key]
  }

  bastion_cloud_config = {
    for c, b in var.bastion_specs : c => {
      ssh_pwauth   = false
      disable_root = true
      users = concat([local.admin_account], b.ssh ? [{
        name                = "jump"
        shell               = "/bin/sh"
        lock_passwd         = true
        ssh_authorized_keys = ["${local.jump_key_options[c]} ${local.ssh_public_key}"]
      }] : [])
      write_files = concat(
        [
          { path = "/etc/ssh/sshd_config.d/10-iss.conf", permissions = "0644", content = local.bastion_sshd[c] },
          { path = "/etc/sysctl.d/90-iss-forward.conf", permissions = "0644", content = "net.ipv4.ip_forward = 1\n" },
        ],
        [
          { path = "/etc/iss/tailscale.env", permissions = "0644", content = local.tailscale_env[c] },
          { path = "/usr/local/sbin/iss-tailscale-up", permissions = "0755", content = file("${path.module}/files/iss-tailscale-up") },
          { path = "/etc/systemd/system/iss-tailscale-up.service", permissions = "0644", content = file("${path.module}/files/iss-tailscale-up.service") },
          { path = "/usr/local/sbin/iss-mss-clamp", permissions = "0755", content = local.mss_clamp },
          { path = "/etc/systemd/system/iss-mss-clamp.service", permissions = "0644", content = file("${path.module}/files/iss-mss-clamp.service") },
        ],
      )
      runcmd = concat(
        [
          ["sh", "-c", "sshd -t && systemctl daemon-reload && systemctl disable --now ssh.socket && systemctl enable ssh.service && systemctl restart ssh.service"],
          ["sysctl", "--system"],
        ],
        [["sh", "-c", local.tailscale_install]],
        c == "aws" ? [["snap", "install", "aws-cli", "--classic"]] : [],
        [
          ["systemctl", "daemon-reload"],
          ["systemctl", "enable", "--now", "iss-mss-clamp.service"],
          ["systemctl", "enable", "--now", "--no-block", "iss-tailscale-up.service"],
        ],
      )
    }
  }

  vm_cloud_config = {
    for k, s in var.vm_specs : k => {
      ssh_pwauth   = false
      disable_root = true
      users        = [local.admin_account]
      write_files = [
        { path = "/etc/ssh/sshd_config.d/10-iss.conf", permissions = "0644", content = local.vm_sshd[k] },
        { path = "/etc/iss/registry-auth.json", permissions = "0644", content = "${lookup(var.registry_auth, k, jsonencode({ cloud = s.cloud }))}\n" },
      ]
      runcmd = [
        ["sh", "-c", "sshd -t && systemctl try-reload-or-restart ssh"],
      ]
    }
  }
}
