variable "active_group_assignments" {
  description = <<-DESC
    Active PIM assignments to a privileged access group (azuread_privileged_access_group_assignment_schedule),
    keyed by a stable logical name. Grants an active (already effective) membership or ownership.
    Same reference and duration rules as eligible_group_assignments.
  DESC

  type = map(object({
    group_key            = optional(string)
    group_id             = optional(string)
    principal_id         = string
    assignment_type      = optional(string, "member")
    justification        = optional(string)
    ticket_number        = optional(string)
    ticket_system        = optional(string)
    start_date           = optional(string)
    expiration_date      = optional(string)
    duration             = optional(string)
    permanent_assignment = optional(bool)
  }))

  default = {}

  validation {
    condition     = alltrue([for k, v in var.active_group_assignments : (v.group_key != null) != (v.group_id != null)])
    error_message = "each active_group_assignments entry must set exactly one of group_key or group_id."
  }

  validation {
    condition     = alltrue([for k, v in var.active_group_assignments : contains(["member", "owner"], v.assignment_type)])
    error_message = "assignment_type must be either member or owner."
  }

  validation {
    condition     = alltrue([for k, v in var.active_group_assignments : v.expiration_date != null || v.duration != null || coalesce(v.permanent_assignment, false)])
    error_message = "each active_group_assignments entry must set at least one of expiration_date, duration or permanent_assignment."
  }
}

variable "eligible_group_assignments" {
  description = <<-DESC
    Eligible PIM assignments to a privileged access group (azuread_privileged_access_group_eligibility_schedule),
    keyed by a stable logical name. Makes a principal ELIGIBLE to activate membership or ownership
    of the group. principal_id must be a user or a group (not a service principal). Provide the
    target group with exactly one of group_key or group_id, and at least one of expiration_date,
    duration or permanent_assignment.
  DESC

  type = map(object({
    group_key            = optional(string)
    group_id             = optional(string)
    principal_id         = string
    assignment_type      = optional(string, "member")
    justification        = optional(string)
    ticket_number        = optional(string)
    ticket_system        = optional(string)
    start_date           = optional(string)
    expiration_date      = optional(string)
    duration             = optional(string)
    permanent_assignment = optional(bool)
  }))

  default = {}

  validation {
    condition     = alltrue([for k, v in var.eligible_group_assignments : (v.group_key != null) != (v.group_id != null)])
    error_message = "each eligible_group_assignments entry must set exactly one of group_key or group_id."
  }

  validation {
    condition     = alltrue([for k, v in var.eligible_group_assignments : contains(["member", "owner"], v.assignment_type)])
    error_message = "assignment_type must be either member or owner."
  }

  validation {
    condition     = alltrue([for k, v in var.eligible_group_assignments : v.expiration_date != null || v.duration != null || coalesce(v.permanent_assignment, false)])
    error_message = "each eligible_group_assignments entry must set at least one of expiration_date, duration or permanent_assignment."
  }
}

variable "groups" {
  description = <<-DESC
    Map of Entra (Azure AD) groups to create, keyed by a stable logical name (the key is the
    default display name). Each group can be a security group and/or a Microsoft 365 (Unified)
    group, with owners and membership.

    Membership is controlled by membership_management:
      - "inline"   (default): members are set on the group itself (azuread_group). Terraform owns
                              the full member list.
      - "separate":           the group is created without a member list (azuread_group_without_members)
                              and each member is a standalone azuread_group_member. Terraform owns
                              only those specific memberships and leaves any others alone. This is
                              the safe pattern when membership is also managed outside Terraform.

    The external_senders_allowed, auto_subscribe_new_members, hide_from_address_lists and
    hide_from_outlook_clients properties are a known Microsoft Graph issue: they can only be set
    when authenticating as a member user, not as a service principal. Leave them null in CI.
  DESC

  type = map(object({
    display_name            = optional(string)
    description             = optional(string)
    security_enabled        = optional(bool, true)
    mail_enabled            = optional(bool, false)
    mail_nickname           = optional(string)
    types                   = optional(set(string), [])
    assignable_to_role      = optional(bool)
    behaviors               = optional(set(string))
    theme                   = optional(string)
    visibility              = optional(string)
    provisioning_options    = optional(set(string))
    prevent_duplicate_names = optional(bool, true)
    onpremises_group_type   = optional(string)
    writeback_enabled       = optional(bool)
    administrative_unit_ids = optional(set(string))

    dynamic_membership = optional(object({
      enabled = bool
      rule    = string
    }))

    owners                = optional(set(string), [])
    members               = optional(set(string), [])
    membership_management = optional(string, "inline")

    # User-authentication-only properties (see the note above); leave null under a service principal.
    external_senders_allowed   = optional(bool)
    auto_subscribe_new_members = optional(bool)
    hide_from_address_lists    = optional(bool)
    hide_from_outlook_clients  = optional(bool)
  }))

  default = {}

  validation {
    condition = alltrue([
      for k, v in var.groups : contains(["inline", "separate"], v.membership_management)
    ])
    error_message = "membership_management must be either inline or separate."
  }

  validation {
    condition = alltrue([
      for k, v in var.groups : v.security_enabled || v.mail_enabled
    ])
    error_message = "each group must set at least one of security_enabled or mail_enabled."
  }

  validation {
    condition = alltrue([
      for k, v in var.groups : v.visibility == null ? true : contains(["Private", "Public", "Hiddenmembership"], v.visibility)
    ])
    error_message = "visibility must be one of Private, Public or Hiddenmembership."
  }

  validation {
    condition = alltrue([
      for k, v in var.groups : v.theme == null ? true : contains(["Blue", "Green", "Orange", "Pink", "Purple", "Red", "Teal"], v.theme)
    ])
    error_message = "theme must be one of Blue, Green, Orange, Pink, Purple, Red or Teal."
  }

  # Dynamic membership needs the DynamicMembership type and cannot coexist with a static member list.
  validation {
    condition = alltrue([
      for k, v in var.groups :
      v.dynamic_membership == null ? true : (contains(v.types, "DynamicMembership") && length(v.members) == 0)
    ])
    error_message = "dynamic_membership requires \"DynamicMembership\" in types and cannot be combined with a static members set."
  }

  # Mail-enabled groups are Microsoft 365 (Unified) groups and need a mail nickname.
  validation {
    condition = alltrue([
      for k, v in var.groups : v.mail_enabled ? (contains(v.types, "Unified") && v.mail_nickname != null) : true
    ])
    error_message = "mail_enabled groups must include \"Unified\" in types and set mail_nickname."
  }

  # Role-assignable groups must be security groups.
  validation {
    condition = alltrue([
      for k, v in var.groups : coalesce(v.assignable_to_role, false) ? v.security_enabled : true
    ])
    error_message = "assignable_to_role can only be set on security-enabled groups."
  }
}

variable "role_management_policies" {
  description = <<-DESC
    PIM role management policies for a group (azuread_group_role_management_policy), keyed by a
    stable logical name. Entra creates these policies automatically for a PIM-managed group, so the
    resource adopts and updates the existing policy. Provide the target group with exactly one of
    group_key or group_id, and role_id of member or owner.
  DESC

  type = map(object({
    group_key = optional(string)
    group_id  = optional(string)
    role_id   = string

    activation_rules = optional(object({
      maximum_duration                                   = optional(string)
      require_approval                                   = optional(bool)
      require_justification                              = optional(bool)
      require_multifactor_authentication                 = optional(bool)
      require_ticket_info                                = optional(bool)
      required_conditional_access_authentication_context = optional(string)
      approval_stage = optional(object({
        primary_approvers = list(object({
          object_id = string
          type      = string
        }))
      }))
    }))

    active_assignment_rules = optional(object({
      expiration_required                = optional(bool)
      expire_after                       = optional(string)
      require_justification              = optional(bool)
      require_multifactor_authentication = optional(bool)
      require_ticket_info                = optional(bool)
    }))

    eligible_assignment_rules = optional(object({
      expiration_required = optional(bool)
      expire_after        = optional(string)
    }))

    notification_rules = optional(object({
      active_assignments = optional(object({
        admin_notifications    = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
        approver_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
        assignee_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
      }))
      eligible_activations = optional(object({
        admin_notifications    = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
        approver_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
        assignee_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
      }))
      eligible_assignments = optional(object({
        admin_notifications    = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
        approver_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
        assignee_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))
      }))
    }))
  }))

  default = {}

  validation {
    condition     = alltrue([for k, v in var.role_management_policies : (v.group_key != null) != (v.group_id != null)])
    error_message = "each role_management_policies entry must set exactly one of group_key or group_id."
  }

  validation {
    condition     = alltrue([for k, v in var.role_management_policies : contains(["member", "owner"], v.role_id)])
    error_message = "role_id must be either member or owner."
  }
}
