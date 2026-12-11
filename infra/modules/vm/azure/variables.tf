variable "config" {
  description = "infra/config.json as a whole; this module uses prefix, ssh.user and ssh.bastion_port"
  type = object({
    prefix = string
    ssh    = object({ user = string, bastion_port = number })
  })
}

variable "name" {
  description = "Which VM of config.json \"vms.instances\""
  type        = string
}

variable "vm" {
  description = "This VM in Azure's names (modules/vm): size, disk, image, roles"
  type = object({
    ip_index  = number
    bastion   = bool
    size      = string
    disk_type = string
    disk_gb   = number
    image     = object({ publisher = string, offer = string, sku = string })
    roles     = list(string)
  })
}

variable "zone" {
  description = "The Azure zone, e.g. 1"
  type        = string
}

variable "network" {
  description = "clouds.azure.network: the subnets' ranges"
  type = object({
    subnet_cidr   = string
    public_subnet = string
  })
}

variable "subnets" {
  description = "Where the VM goes (modules/network): private = the VMs, public = the bastion"
  type = object({
    private = string
    public  = string
  })
}

variable "route_table" {
  description = "The private subnet's route table: the bastion adds 0.0.0.0/0 -> itself there (NAT)"
  type        = string
}

variable "resource_group" {
  description = "The resource group (modules/network)"
  type        = string
}

variable "location" {
  description = "The Azure region (modules/network)"
  type        = string
}

variable "secret_ids" {
  description = "The secrets this VM reads: config.json name => its id in Azure (modules/secrets)"
  type        = map(string)
}

variable "peer_cidrs" {
  description = "The subnets of the other clouds in use: the bastion routes them through itself (Tailscale)"
  type        = list(string)
}

variable "ssh_key" {
  description = "The public half of ssh.key_file: ssh.user logs in with it"
  type        = string
}
