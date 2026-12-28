resource "openstack_networking_secgroup_v2" "dc" {
  name        = "lab-dc-sg"
  description = "RDP + ping to the lab DC"
}

resource "openstack_networking_secgroup_rule_v2" "rdp" {
  security_group_id = openstack_networking_secgroup_v2.dc.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 3389
  port_range_max    = 3389
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "openstack_networking_secgroup_rule_v2" "ssh" {
  security_group_id = openstack_networking_secgroup_v2.dc.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "tcp"
  port_range_min    = 22
  port_range_max    = 22
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "openstack_networking_secgroup_rule_v2" "icmp" {
  security_group_id = openstack_networking_secgroup_v2.dc.id
  direction         = "ingress"
  ethertype         = "IPv4"
  protocol          = "icmp"
  remote_ip_prefix  = "0.0.0.0/0"
}

resource "openstack_compute_instance_v2" "dc" {
  name            = "lab-dc01"
  image_name      = "Windows Server 2022 Standard"
  flavor_name     = "m1.xlarge"
  security_groups = [openstack_networking_secgroup_v2.dc.name]

  network {
    name = "External Network"
  }

  # Retired 2026-12-21 (admin password lost). Kept as a fallback, do not delete.
  power_state = "shutoff"

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [image_name]
  }
}
# Replacement DC. The old lab-dc01 stays (shut off) until this one is verified.
resource "openstack_compute_instance_v2" "dc02" {
  name            = "lab-dc02"
  image_name      = "Windows Server 2022 Standard"
  flavor_name     = "m1.xlarge"
  security_groups = [openstack_networking_secgroup_v2.dc.name]

  network {
    name = "External Network"
  }

  # The live domain controller. Without this, an image rename could make
  # Terraform replace the VM and destroy the directory.
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [image_name]
  }
}
