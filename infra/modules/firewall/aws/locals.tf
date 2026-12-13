locals {
  internet_egress = {
    for pair in setproduct(var.services, toset([80, 443])) :
    "${pair[0]}:${pair[1]}" => { service = pair[0], port = pair[1] }
  }

  web_rules = { for pair in setproduct(var.web_groups, var.web_cidrs, var.web_ports) : (pair[0] == "ui" ? "${pair[1]}:${pair[2]}" : "${pair[0]}:${pair[1]}:${pair[2]}") => { group = pair[0], cidr = pair[1], port = pair[2] } }
}
