# The bucket bindings used to be keyed by the VM only. Without these blocks the old binding would be destroyed
# next to the new one (the same member and role), and the destroy can remove what the create just added.
# Once applied, this file can be deleted.

moved {
  from = google_storage_bucket_iam_member.artifacts["k3s-control-plane-1"]
  to   = google_storage_bucket_iam_member.bucket["k3s-control-plane-1/roles/storage.objectViewer"]
}

moved {
  from = google_storage_bucket_iam_member.artifacts["k3s-control-plane-2"]
  to   = google_storage_bucket_iam_member.bucket["k3s-control-plane-2/roles/storage.objectViewer"]
}

moved {
  from = google_storage_bucket_iam_member.artifacts["k3s-control-plane-3"]
  to   = google_storage_bucket_iam_member.bucket["k3s-control-plane-3/roles/storage.objectViewer"]
}

moved {
  from = google_storage_bucket_iam_member.artifacts["k3s-worker-node-1"]
  to   = google_storage_bucket_iam_member.bucket["k3s-worker-node-1/roles/storage.objectViewer"]
}

moved {
  from = google_storage_bucket_iam_member.artifacts["k3s-worker-node-2"]
  to   = google_storage_bucket_iam_member.bucket["k3s-worker-node-2/roles/storage.objectViewer"]
}

moved {
  from = google_storage_bucket_iam_member.artifacts["k3s-worker-node-3"]
  to   = google_storage_bucket_iam_member.bucket["k3s-worker-node-3/roles/storage.objectViewer"]
}
