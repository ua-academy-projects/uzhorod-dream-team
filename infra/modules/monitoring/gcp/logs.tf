locals {
  pods = var.managed ? join(" AND ", [
    "resource.type=\"k8s_pod\"",
    "log_id(\"events\")",
    "jsonPayload.type=\"Warning\"",
    "jsonPayload.reason=(\"BackOff\" OR \"Failed\")",
    ]) : join(" AND ", [
    "resource.type=\"gce_instance\"",
    "log_id(\"syslog\")",
    "jsonPayload.message=~\"CrashLoopBackOff|ImagePullBackOff|ErrImagePull|CreateContainerConfigError\"",
  ])
}
