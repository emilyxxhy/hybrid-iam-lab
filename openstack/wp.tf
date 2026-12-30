# openstack/wp.tf — WordPress SP for Entra SAML (Phase 2a)

resource "openstack_networking_secgroup_v2" "wp" {
  name        = "lab-wp-sg"
  description = "SSH + HTTP/HTTPS + ping to the WordPress SP"
}

# One resource, three rules: for_each over a map of name => port
resource "openstack_networking_secgroup_rule_v2" "wp_tcp" {
  for_each = {
    ssh   = 22
    http  = 80
    https = 443
  }

  security_group_id = openstack_networking_secgroup_v2.wp.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = each.value
  port_range_max    = each.value
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "openstack_networking_secgroup_rule_v2" "wp_icmp" {
  security_group_id = openstack_networking_secgroup_v2.wp.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "icmp"
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "openstack_compute_instance_v2" "wp" {
  name            = "lab-wp01"
  image_name      = "Ubuntu 24.04"
  flavor_name     = "m1.medium"
  key_pair        = "EmilyHuynh1111"
  security_groups = [openstack_networking_secgroup_v2.wp.name]

  network {
    name = "External Network"
  }

  # WordPress was set up by hand. Without this, an image rename or a new key
  # could make Terraform rebuild the VM and wipe it.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [image_name]
  }
}
