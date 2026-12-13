output "dc_ip" {
  value = openstack_compute_instance_v2.dc.access_ip_v4
}


output "wp_ip" {
  value = openstack_compute_instance_v2.wp.access_ip_v4
}
