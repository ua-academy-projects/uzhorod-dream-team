moved {
  from = google_container_cluster.this
  to   = google_container_cluster.gke
}

moved {
  from = google_container_node_pool.this
  to   = google_container_node_pool.nodes
}
