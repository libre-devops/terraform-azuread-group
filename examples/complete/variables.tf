variable "enable_pim" {
  description = <<-DESC
    Whether to exercise the PIM-for-Groups surface (a role-assignable privileged group, an eligible
    group principal, an eligibility schedule, and a role management policy). Off by default: PIM
    for Groups behaves inconsistently in fully automated runs (policy auto-import, provisioning
    latency) and the core group surface should prove reliably first. Flip it on to exercise PIM in
    a tenant with the required schedule and policy permissions.
  DESC
  type        = bool
  default     = false
}

variable "short" {
  description = "Infix: short product code used in resource names."
  type        = string
  default     = "ldo"
}
