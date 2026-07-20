output "active_assignment_schedule_ids" {
  description = "Map of active PIM assignment key to its request id and provisioning status."
  value = {
    for k, v in azuread_privileged_access_group_assignment_schedule.this : k => {
      id     = v.id
      status = v.status
    }
  }
}

output "administrative_unit_ids_zipmap" {
  description = "Map of administrative unit key to an object of its name and object id, for easy composition."
  value       = { for k, v in azuread_administrative_unit.this : k => { name = v.display_name, id = v.object_id } }
}

output "administrative_unit_member_ids" {
  description = "Map of standalone administrative unit membership key to its resource id."
  value       = { for k, v in azuread_administrative_unit_member.this : k => v.id }
}

output "administrative_unit_object_ids" {
  description = "Map of administrative unit key to object id."
  value       = { for k, v in azuread_administrative_unit.this : k => v.object_id }
}

output "administrative_unit_role_member_ids" {
  description = "Map of administrative unit scoped role membership key to its resource id."
  value       = { for k, v in azuread_administrative_unit_role_member.this : k => v.id }
}

output "administrative_units" {
  description = "Map of administrative unit key to its useful attributes."
  value = {
    for k, v in azuread_administrative_unit.this : k => {
      object_id                 = v.object_id
      display_name              = v.display_name
      description               = v.description
      hidden_membership_enabled = v.hidden_membership_enabled
      members                   = v.members
    }
  }
}

output "eligible_assignment_schedule_ids" {
  description = "Map of eligible PIM assignment key to its request id and provisioning status."
  value = {
    for k, v in azuread_privileged_access_group_eligibility_schedule.this : k => {
      id     = v.id
      status = v.status
    }
  }
}

output "group_ids_zipmap" {
  description = "Map of group key to an object of its name and object id, for easy composition."
  value = merge(
    { for k, v in azuread_group.this : k => { name = v.display_name, id = v.object_id } },
    { for k, v in azuread_group_without_members.this : k => { name = v.display_name, id = v.object_id } },
  )
}

output "group_object_ids" {
  description = "Map of group key to object id, across both inline and separate membership modes."
  value       = local.group_object_ids
}

output "groups" {
  description = "Map of group key to its useful attributes, across both membership modes."
  value = merge(
    {
      for k, v in azuread_group.this : k => {
        object_id        = v.object_id
        display_name     = v.display_name
        mail             = v.mail
        mail_enabled     = v.mail_enabled
        security_enabled = v.security_enabled
      }
    },
    {
      for k, v in azuread_group_without_members.this : k => {
        object_id        = v.object_id
        display_name     = v.display_name
        mail             = v.mail
        mail_enabled     = v.mail_enabled
        security_enabled = v.security_enabled
      }
    },
  )
}

output "role_management_policy_ids" {
  description = "Map of role management policy key to the policy id."
  value       = { for k, v in azuread_group_role_management_policy.this : k => v.id }
}
