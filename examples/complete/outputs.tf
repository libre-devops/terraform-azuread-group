output "administrative_unit_member_ids" {
  description = "Standalone administrative unit membership ids (empty unless au_member_object_id is set)."
  value       = module.groups.administrative_unit_member_ids
}

output "administrative_unit_object_ids" {
  description = "Object ids of the created administrative units, keyed by unit name."
  value       = module.groups.administrative_unit_object_ids
}

output "administrative_unit_role_member_ids" {
  description = "Scoped directory role membership ids, keyed by logical name."
  value       = module.groups.administrative_unit_role_member_ids
}

output "eligible_assignment_schedule_ids" {
  description = "Eligible PIM assignment schedule ids (empty unless enable_pim is set)."
  value       = module.pim.eligible_assignment_schedule_ids
}

output "group_object_ids" {
  description = "Object ids of all created groups (core plus PIM), keyed by group name."
  value       = merge(module.groups.group_object_ids, module.pim_groups.group_object_ids)
}

output "groups" {
  description = "Useful attributes of the core groups."
  value       = module.groups.groups
}

output "role_management_policy_ids" {
  description = "Role management policy ids (empty unless enable_pim is set)."
  value       = module.pim.role_management_policy_ids
}
