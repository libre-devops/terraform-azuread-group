data "azuread_client_config" "current" {}

locals {
  groups = var.groups

  inline_groups   = { for k, v in local.groups : k => v if v.membership_management == "inline" }
  separate_groups = { for k, v in local.groups : k => v if v.membership_management == "separate" }

  # In separate mode, each member becomes a standalone azuread_group_member resource.
  separate_members = merge([
    for k, v in local.separate_groups : { for m in v.members : "${k}|${m}" => { group = k, member = m } }
  ]...)

  # Group object ids across both resource types, so PIM and outputs can resolve a group by key
  # regardless of its membership mode.
  group_object_ids = merge(
    { for k, v in azuread_group.this : k => v.object_id },
    { for k, v in azuread_group_without_members.this : k => v.object_id },
  )
}

# Inline-membership groups: Terraform owns the full member list.
resource "azuread_group" "this" {
  for_each = local.inline_groups

  display_name            = coalesce(each.value.display_name, each.key)
  description             = each.value.description
  security_enabled        = each.value.security_enabled
  mail_enabled            = each.value.mail_enabled
  mail_nickname           = each.value.mail_nickname
  types                   = length(each.value.types) > 0 ? each.value.types : null
  assignable_to_role      = each.value.assignable_to_role
  behaviors               = each.value.behaviors
  theme                   = each.value.theme
  visibility              = each.value.visibility
  provisioning_options    = each.value.provisioning_options
  prevent_duplicate_names = each.value.prevent_duplicate_names
  onpremises_group_type   = each.value.onpremises_group_type
  writeback_enabled       = each.value.writeback_enabled
  administrative_unit_ids = each.value.administrative_unit_ids
  owners                  = length(each.value.owners) > 0 ? each.value.owners : null
  members                 = length(each.value.members) > 0 ? each.value.members : null

  external_senders_allowed   = each.value.external_senders_allowed
  auto_subscribe_new_members = each.value.auto_subscribe_new_members
  hide_from_address_lists    = each.value.hide_from_address_lists
  hide_from_outlook_clients  = each.value.hide_from_outlook_clients

  dynamic "dynamic_membership" {
    for_each = each.value.dynamic_membership != null ? [each.value.dynamic_membership] : []
    content {
      enabled = dynamic_membership.value.enabled
      rule    = dynamic_membership.value.rule
    }
  }
}

# Separate-membership groups: the group never manages members, so azuread_group_member can own
# specific memberships without conflict.
resource "azuread_group_without_members" "this" {
  for_each = local.separate_groups

  display_name            = coalesce(each.value.display_name, each.key)
  description             = each.value.description
  security_enabled        = each.value.security_enabled
  mail_enabled            = each.value.mail_enabled
  mail_nickname           = each.value.mail_nickname
  types                   = length(each.value.types) > 0 ? each.value.types : null
  assignable_to_role      = each.value.assignable_to_role
  behaviors               = each.value.behaviors
  theme                   = each.value.theme
  visibility              = each.value.visibility
  provisioning_options    = each.value.provisioning_options
  prevent_duplicate_names = each.value.prevent_duplicate_names
  onpremises_group_type   = each.value.onpremises_group_type
  writeback_enabled       = each.value.writeback_enabled
  administrative_unit_ids = each.value.administrative_unit_ids
  owners                  = length(each.value.owners) > 0 ? each.value.owners : null

  external_senders_allowed   = each.value.external_senders_allowed
  auto_subscribe_new_members = each.value.auto_subscribe_new_members
  hide_from_address_lists    = each.value.hide_from_address_lists
  hide_from_outlook_clients  = each.value.hide_from_outlook_clients

  dynamic "dynamic_membership" {
    for_each = each.value.dynamic_membership != null ? [each.value.dynamic_membership] : []
    content {
      enabled = dynamic_membership.value.enabled
      rule    = dynamic_membership.value.rule
    }
  }
}

resource "azuread_group_member" "this" {
  for_each = local.separate_members

  group_object_id  = azuread_group_without_members.this[each.value.group].object_id
  member_object_id = each.value.member
}

# ---------------------------------------------------------------------------------------------------
# PIM for Groups (Identity Governance)
# ---------------------------------------------------------------------------------------------------

resource "azuread_privileged_access_group_eligibility_schedule" "this" {
  for_each = var.eligible_group_assignments

  group_id             = each.value.group_id != null ? each.value.group_id : local.group_object_ids[each.value.group_key]
  principal_id         = each.value.principal_id
  assignment_type      = each.value.assignment_type
  justification        = each.value.justification
  ticket_number        = each.value.ticket_number
  ticket_system        = each.value.ticket_system
  start_date           = each.value.start_date
  expiration_date      = each.value.expiration_date
  duration             = each.value.duration
  permanent_assignment = each.value.permanent_assignment
}

resource "azuread_privileged_access_group_assignment_schedule" "this" {
  for_each = var.active_group_assignments

  group_id             = each.value.group_id != null ? each.value.group_id : local.group_object_ids[each.value.group_key]
  principal_id         = each.value.principal_id
  assignment_type      = each.value.assignment_type
  justification        = each.value.justification
  ticket_number        = each.value.ticket_number
  ticket_system        = each.value.ticket_system
  start_date           = each.value.start_date
  expiration_date      = each.value.expiration_date
  duration             = each.value.duration
  permanent_assignment = each.value.permanent_assignment
}

resource "azuread_group_role_management_policy" "this" {
  for_each = var.role_management_policies

  group_id = each.value.group_id != null ? each.value.group_id : local.group_object_ids[each.value.group_key]
  role_id  = each.value.role_id

  dynamic "activation_rules" {
    for_each = each.value.activation_rules != null ? [each.value.activation_rules] : []
    content {
      maximum_duration                                   = activation_rules.value.maximum_duration
      require_approval                                   = activation_rules.value.require_approval
      require_justification                              = activation_rules.value.require_justification
      require_multifactor_authentication                 = activation_rules.value.require_multifactor_authentication
      require_ticket_info                                = activation_rules.value.require_ticket_info
      required_conditional_access_authentication_context = activation_rules.value.required_conditional_access_authentication_context

      dynamic "approval_stage" {
        for_each = activation_rules.value.approval_stage != null ? [activation_rules.value.approval_stage] : []
        content {
          dynamic "primary_approver" {
            for_each = approval_stage.value.primary_approvers
            content {
              object_id = primary_approver.value.object_id
              type      = primary_approver.value.type
            }
          }
        }
      }
    }
  }

  dynamic "active_assignment_rules" {
    for_each = each.value.active_assignment_rules != null ? [each.value.active_assignment_rules] : []
    content {
      expiration_required                = active_assignment_rules.value.expiration_required
      expire_after                       = active_assignment_rules.value.expire_after
      require_justification              = active_assignment_rules.value.require_justification
      require_multifactor_authentication = active_assignment_rules.value.require_multifactor_authentication
      require_ticket_info                = active_assignment_rules.value.require_ticket_info
    }
  }

  dynamic "eligible_assignment_rules" {
    for_each = each.value.eligible_assignment_rules != null ? [each.value.eligible_assignment_rules] : []
    content {
      expiration_required = eligible_assignment_rules.value.expiration_required
      expire_after        = eligible_assignment_rules.value.expire_after
    }
  }

  dynamic "notification_rules" {
    for_each = each.value.notification_rules != null ? [each.value.notification_rules] : []
    content {
      dynamic "active_assignments" {
        for_each = notification_rules.value.active_assignments != null ? [notification_rules.value.active_assignments] : []
        content {
          dynamic "admin_notifications" {
            for_each = active_assignments.value.admin_notifications != null ? [active_assignments.value.admin_notifications] : []
            content {
              notification_level    = admin_notifications.value.notification_level
              default_recipients    = admin_notifications.value.default_recipients
              additional_recipients = admin_notifications.value.additional_recipients
            }
          }
          dynamic "approver_notifications" {
            for_each = active_assignments.value.approver_notifications != null ? [active_assignments.value.approver_notifications] : []
            content {
              notification_level    = approver_notifications.value.notification_level
              default_recipients    = approver_notifications.value.default_recipients
              additional_recipients = approver_notifications.value.additional_recipients
            }
          }
          dynamic "assignee_notifications" {
            for_each = active_assignments.value.assignee_notifications != null ? [active_assignments.value.assignee_notifications] : []
            content {
              notification_level    = assignee_notifications.value.notification_level
              default_recipients    = assignee_notifications.value.default_recipients
              additional_recipients = assignee_notifications.value.additional_recipients
            }
          }
        }
      }

      dynamic "eligible_activations" {
        for_each = notification_rules.value.eligible_activations != null ? [notification_rules.value.eligible_activations] : []
        content {
          dynamic "admin_notifications" {
            for_each = eligible_activations.value.admin_notifications != null ? [eligible_activations.value.admin_notifications] : []
            content {
              notification_level    = admin_notifications.value.notification_level
              default_recipients    = admin_notifications.value.default_recipients
              additional_recipients = admin_notifications.value.additional_recipients
            }
          }
          dynamic "approver_notifications" {
            for_each = eligible_activations.value.approver_notifications != null ? [eligible_activations.value.approver_notifications] : []
            content {
              notification_level    = approver_notifications.value.notification_level
              default_recipients    = approver_notifications.value.default_recipients
              additional_recipients = approver_notifications.value.additional_recipients
            }
          }
          dynamic "assignee_notifications" {
            for_each = eligible_activations.value.assignee_notifications != null ? [eligible_activations.value.assignee_notifications] : []
            content {
              notification_level    = assignee_notifications.value.notification_level
              default_recipients    = assignee_notifications.value.default_recipients
              additional_recipients = assignee_notifications.value.additional_recipients
            }
          }
        }
      }

      dynamic "eligible_assignments" {
        for_each = notification_rules.value.eligible_assignments != null ? [notification_rules.value.eligible_assignments] : []
        content {
          dynamic "admin_notifications" {
            for_each = eligible_assignments.value.admin_notifications != null ? [eligible_assignments.value.admin_notifications] : []
            content {
              notification_level    = admin_notifications.value.notification_level
              default_recipients    = admin_notifications.value.default_recipients
              additional_recipients = admin_notifications.value.additional_recipients
            }
          }
          dynamic "approver_notifications" {
            for_each = eligible_assignments.value.approver_notifications != null ? [eligible_assignments.value.approver_notifications] : []
            content {
              notification_level    = approver_notifications.value.notification_level
              default_recipients    = approver_notifications.value.default_recipients
              additional_recipients = approver_notifications.value.additional_recipients
            }
          }
          dynamic "assignee_notifications" {
            for_each = eligible_assignments.value.assignee_notifications != null ? [eligible_assignments.value.assignee_notifications] : []
            content {
              notification_level    = assignee_notifications.value.notification_level
              default_recipients    = assignee_notifications.value.default_recipients
              additional_recipients = assignee_notifications.value.additional_recipients
            }
          }
        }
      }
    }
  }
}
