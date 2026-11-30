
variable "allowed_ip_cidr" {
  description = "Approved public IPv4 CIDR for staging API access"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.allowed_ip_cidr)) && endswith(var.allowed_ip_cidr, "/32")
    error_message = "Provide a single IPv4 address using /32 notation."
  }
}
