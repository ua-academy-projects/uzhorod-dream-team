from __future__ import annotations

import ipaddress

DOCUMENTATION = r"""
name: config_errors
short_description: Rules of config.json that JSON Schema cannot express
description:
  - Returns one message per broken rule, the same texts as the Terraform module layout; an empty list means the config is fine.
options:
  _input:
    description: Parsed config.json.
    type: dict
    required: true
"""

SMALL_TYPES = {
    "gcp": {"e2-micro", "f1-micro", "g1-small"},
    "azure": {"Standard_B1ls", "Standard_B1s", "Standard_B2ats_v2", "Standard_B2ts_v2", "Standard_B2pts_v2"},
    "aws": {"t3.nano", "t3.micro", "t3a.nano", "t3a.micro", "t2.nano", "t2.micro", "t4g.nano", "t4g.micro"},
}
SIZES = ("machine_type", "image", "disk_type")
TAILNET = "100.64.0.0/10"
PRIVATE_RANGES = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")


def overlap(a, b):
    try:
        return ipaddress.ip_network(a, strict=False).overlaps(ipaddress.ip_network(b, strict=False))
    except ValueError:
        return False


def k8s_overlaps(clouds, k8s):
    top = []
    if "gcp" in clouds:
        top += [clouds["gcp"].get("subnet_cidr"), clouds["gcp"].get("psa_cidr")]
    if "aws" in clouds:
        top.append(clouds["aws"].get("vpc_cidr"))
    if "azure" in clouds:
        top.append(clouds["azure"].get("vnet_cidr"))
    top.append(TAILNET)
    ranges = [("kubernetes.pod_cidr ", k8s.get("pod_cidr")), ("kubernetes.service_cidr ", k8s.get("service_cidr"))]
    pairs = [(ranges[0], ranges[1])] + [(r, ("", t)) for r in ranges for t in top if t]
    return ["%s%s and %s%s overlap" % (a[0], a[1], b[0], b[1]) for a, b in pairs if overlap(a[1], b[1])]


def apiserver_ok(azure, cidr):
    try:
        net = ipaddress.ip_network(cidr, strict=False)
        return net.subnet_of(ipaddress.ip_network(azure["vnet_cidr"], strict=False)) and not net.overlaps(ipaddress.ip_network(azure["subnet_cidr"], strict=False))
    except (KeyError, TypeError, ValueError):
        return False


def private_range(cidr):
    try:
        net = ipaddress.ip_network(cidr, strict=False)
        return next((r for r in PRIVATE_RANGES if net.subnet_of(ipaddress.ip_network(r))), None), net.prefixlen
    except (TypeError, ValueError):
        return None, 0


def eks_errors(config, aws, k8s):
    errors = []
    pods, pods_prefix = private_range(k8s.get("pod_cidr"))
    if not 16 <= pods_prefix <= 23 or pods is None or pods != private_range(aws.get("vpc_cidr"))[0]:
        errors.append("EKS needs kubernetes.pod_cidr between /16 and /23 in the same private range as clouds.aws.vpc_cidr: it becomes the second range of the VPC, for nodes and pods.")
    services, services_prefix = private_range(k8s.get("service_cidr"))
    if not 12 <= services_prefix <= 24 or services is None:
        errors.append("EKS needs kubernetes.service_cidr between /12 and /24 inside 10.0.0.0/8, 172.16.0.0/12 or 192.168.0.0/16.")
    place = dict(config["project"], **aws.get("place", {}))
    if len(aws.get("region", {}).get(place.get("region"), {}).get("zones", {})) < 2:
        errors.append("EKS needs at least two zones in clouds.aws.region.<region>.zones: its subnets must lie in two availability zones.")
    return errors


def config_errors(config):
    errors = []
    clouds = config.get("clouds", {})
    provider = config.get("provider", "gcp")
    vms = config.get("vms", {})
    defaults = config.get("vm_defaults", {})
    vm_cloud = {k: v.get("cloud", provider) for k, v in vms.items()}
    used = sorted(set(vm_cloud.values()))
    k8s = config.get("kubernetes", {"type": "k3s"})
    managed = k8s.get("type") == "managed"
    k8s_cloud = k8s.get("cloud") if managed else None

    missing = sorted({c for c in [provider, "gcp", *vm_cloud.values(), *([k8s_cloud] if managed else [])] if c not in clouds})
    if missing:
        errors.append("clouds.gcp is always required, and clouds.<cloud> for provider and every vms.<key>.cloud; missing: %s." % ", ".join(missing))

    bad_places = []
    for c, entry in clouds.items():
        place = dict(config["project"], **entry.get("place", {}))
        region = entry.get("region", {}).get(place.get("region"))
        if region is None:
            bad_places.append("clouds.%s: region '%s' is not in clouds.%s.region" % (c, place.get("region"), c))
        elif place.get("zone") not in region.get("zones", {}):
            bad_places.append("clouds.%s: zone '%s' is not a zone key of clouds.%s.region.%s" % (c, place.get("zone"), c, place.get("region")))
    if bad_places:
        errors.append("project.region/zone (or clouds.<cloud>.place) must name a region and a zone key of every cloud in clouds: %s." % "; ".join(sorted(bad_places)))

    no_router = [c for c in used if "bastion" not in clouds.get(c, {})]
    if no_router:
        errors.append("Every cloud with VMs needs clouds.<cloud>.bastion, the Tailscale router Ansible reaches its VMs through; missing for: %s." % ", ".join(no_router))

    catalog = []
    small = []
    for k in sorted(vms):
        c = vm_cloud[k]
        for f in SIZES:
            name = vms[k].get(f, defaults.get(f))
            if name not in clouds.get(c, {}).get(f, {}):
                catalog.append("vms.%s.%s '%s' is not in clouds.%s.%s" % (k, f, name, c, f))
        value = clouds.get(c, {}).get("machine_type", {}).get(vms[k].get("machine_type", defaults.get("machine_type")))
        if value in SMALL_TYPES.get(c, set()):
            small.append(k)
    if managed:
        for f in ("machine_type", "disk_type"):
            name = k8s.get("node_pool", {}).get(f)
            if name not in clouds.get(k8s_cloud, {}).get(f, {}):
                catalog.append("kubernetes.node_pool.%s '%s' is not in clouds.%s.%s" % (f, name, k8s_cloud, f))
    if catalog:
        errors.append("Every machine_type, image and disk_type must name an entry of the catalog of the VM's cloud: %s." % "; ".join(catalog))

    ips = [v.get("ip") for v in vms.values()] + [e["bastion"]["ip"] for e in clouds.values() if "bastion" in e]
    twice = sorted({ip for ip in ips if ips.count(ip) > 1})
    if twice:
        errors.append("Every IP in vms.*.ip and clouds.*.bastion.ip must be unique; used twice: %s." % ", ".join(twice))

    servers = [k for k, v in vms.items() if v.get("role", "server") == "server"]
    if not managed and (len(servers) < 3 or len(servers) % 2 == 0):
        errors.append("k3s needs an odd number of servers, at least 3, for the etcd quorum.")
    if small:
        errors.append("A k3s server or agent needs at least 2 GB of memory; choose a larger machine_type for: %s." % ", ".join(small))

    if config.get("public", {}).get("enabled") and not [k for k, v in vms.items() if v.get("role") == "agent" and vm_cloud[k] == "gcp"]:
        errors.append("public.enabled needs at least one agent in GCP; the load balancer sends port 443 only to GCP agents.")

    app = config.get("app", {})
    if managed:
        if "bastion" not in clouds.get(k8s_cloud, {}):
            errors.append("kubernetes.cloud needs clouds.<cloud>.bastion: the cluster API and its nodes are reached through that cloud's Tailscale router.")
        if k8s_cloud != "gcp" and app.get("POSTGRES_BACKEND") == "cloudsql" and "bastion" not in clouds.get("gcp", {}):
            errors.append("A cluster outside GCP with POSTGRES_BACKEND=cloudsql needs clouds.gcp.bastion: Cloud SQL's private IP is reachable only through the GCP router.")
        found = k8s_overlaps(clouds, k8s)
        if found:
            errors.append("kubernetes.pod_cidr and kubernetes.service_cidr must not overlap each other, any subnet, the PSA range or 100.64.0.0/10: %s." % "; ".join(found))
        if k8s_cloud == "azure" and not apiserver_ok(clouds.get("azure", {}), clouds.get("azure", {}).get("apiserver_subnet_cidr")):
            errors.append("AKS needs clouds.azure.apiserver_subnet_cidr inside vnet_cidr and outside subnet_cidr.")
        if k8s_cloud == "aws" and "aws" in clouds:
            errors += eks_errors(config, clouds["aws"], k8s)
    if (app.get("POSTGRES_BACKEND"), app.get("QUEUE_BACKEND"), app.get("SESSION_BACKEND")) != ("cloudsql", "pgmq", "hstore"):
        errors.append("The k3s app needs app.POSTGRES_BACKEND cloudsql, QUEUE_BACKEND pgmq and SESSION_BACKEND hstore.")
    return errors


class FilterModule:
    def filters(self):
        return {"config_errors": config_errors}
