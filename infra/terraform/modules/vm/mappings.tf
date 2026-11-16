locals {
  machine_types = {
    micro  = "e2-micro"
    small  = "e2-small"
    medium = "e2-medium"
  }

  disk_types = {
    standard = "pd-standard"
    balanced = "pd-balanced"
    ssd      = "pd-ssd"
  }

  images = {
    "ubuntu-26.04"         = "ubuntu-os-cloud/ubuntu-2604-lts-amd64"
    "ubuntu-26.04-minimal" = "ubuntu-os-cloud/ubuntu-minimal-2604-lts-amd64"
  }
}
