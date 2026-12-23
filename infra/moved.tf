moved {
  from = module.monitoring[0].module.alerts
  to   = module.monitoring.module.gcp[0].module.alerts
}

moved {
  from = module.monitoring[0].module.dashboard
  to   = module.monitoring.module.gcp[0].module.dashboard
}
