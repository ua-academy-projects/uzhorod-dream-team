locals {
  # AKS has one default (system) pool inside the cluster resource; every other pool is its own resource.
  system_pool_name = one([for name, pool in var.cluster.node_pools : name if pool.system])
  system_pool      = var.cluster.node_pools[local.system_pool_name]
  user_pools       = { for name, pool in var.cluster.node_pools : name => pool if !pool.system }
  days = {
    mon = "Monday", tue = "Tuesday", wed = "Wednesday", thu = "Thursday", fri = "Friday", sat = "Saturday", sun = "Sunday"
  }
}
