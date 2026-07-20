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

variable "administrative_unit_members" {
  description = <<-DESC
    Standalone administrative unit memberships (azuread_administrative_unit_member) for
    separate-mode administrative units, keyed by a stable logical name. Provide the target unit
    with exactly one of administrative_unit_key (a key of administrative_units) or
    administrative_unit_id, and member_object_id of a user or group (service principals cannot be
    administrative unit members).

    member_object_id should be a user or a group NOT managed by Terraform: the azuread group
    resources read administrative unit membership back onto the group, so adding a group this way
    leaves that group's own plan trying to remove it again. Place a group defined in this call with
    its administrative_unit_keys instead.
  DESC

  type = map(object({
    administrative_unit_key = optional(string)
    administrative_unit_id  = optional(string)
    member_object_id        = string
  }))

  default = {}

  validation {
    condition     = alltrue([for k, v in var.administrative_unit_members : (v.administrative_unit_key != null) != (v.administrative_unit_id != null)])
    error_message = "each administrative_unit_members entry must set exactly one of administrative_unit_key or administrative_unit_id."
  }

  validation {
    condition = alltrue([
      for k, v in var.administrative_unit_members :
      v.administrative_unit_key == null ? true : contains(keys(var.administrative_units), v.administrative_unit_key)
    ])
    error_message = "each administrative_unit_key must reference a key of administrative_units."
  }

  # The provider removes standalone memberships when the same unit also owns an inline member list.
  # The contains guard keeps an unknown key failing the exists validation above instead of erroring
  # on the index here.
  validation {
    condition = alltrue([
      for k, v in var.administrative_unit_members :
      v.administrative_unit_key == null ? true : (
        contains(keys(var.administrative_units), v.administrative_unit_key) ? var.administrative_units[v.administrative_unit_key].membership_management == "separate" : true
      )
    ])
    error_message = "administrative_unit_members can only target administrative units with membership_management = \"separate\"."
  }
}

variable "administrative_unit_role_members" {
  description = <<-DESC
    Directory roles scoped to an administrative unit (azuread_administrative_unit_role_member),
    keyed by a stable logical name. Grants a principal the given directory role over the members of
    the unit only. role_object_id is the object id of an ACTIVATED directory role (for example the
    activated_directory_role_object_ids output of terraform-azuread-role-assignment), not the role
    template id. Provide the target unit with exactly one of administrative_unit_key or
    administrative_unit_id, and the member with exactly one of member_group_key or member_object_id
    (users, groups and service principals are all valid role members).
  DESC

  type = map(object({
    administrative_unit_key = optional(string)
    administrative_unit_id  = optional(string)
    role_object_id          = string
    member_group_key        = optional(string)
    member_object_id        = optional(string)
  }))

  default = {}

  validation {
    condition     = alltrue([for k, v in var.administrative_unit_role_members : (v.administrative_unit_key != null) != (v.administrative_unit_id != null)])
    error_message = "each administrative_unit_role_members entry must set exactly one of administrative_unit_key or administrative_unit_id."
  }

  validation {
    condition     = alltrue([for k, v in var.administrative_unit_role_members : (v.member_group_key != null) != (v.member_object_id != null)])
    error_message = "each administrative_unit_role_members entry must set exactly one of member_group_key or member_object_id."
  }

  validation {
    condition = alltrue([
      for k, v in var.administrative_unit_role_members :
      v.administrative_unit_key == null ? true : contains(keys(var.administrative_units), v.administrative_unit_key)
    ])
    error_message = "each administrative_unit_key must reference a key of administrative_units."
  }

  validation {
    condition = alltrue([
      for k, v in var.administrative_unit_role_members :
      v.member_group_key == null ? true : contains(keys(var.groups), v.member_group_key)
    ])
    error_message = "each member_group_key must reference a key of groups."
  }
}

variable "administrative_units" {
  description = <<-DESC
    Map of Entra (Azure AD) administrative units to create, keyed by a stable logical name (the key
    is the default display name).

    Membership is controlled by membership_management, mirroring groups:
      - "inline"   (default): members (users or groups, by object id) are set on the unit itself
                              and Terraform owns the full member list. Note that placing a
                              Terraform-managed group this way causes a persistent diff on that
                              group's administrative_unit_ids; prefer the group's
                              administrative_unit_keys for groups defined in this call.
      - "separate":           the unit is created with membership unmanaged and each membership is
                              a standalone entry in administrative_unit_members. Terraform owns
                              only those memberships and leaves any others alone.
  DESC

  type = map(object({
    display_name              = optional(string)
    description               = optional(string)
    hidden_membership_enabled = optional(bool)
    prevent_duplicate_names   = optional(bool, true)
    members                   = optional(set(string), [])
    membership_management     = optional(string, "inline")
  }))

  default = {}

  validation {
    condition = alltrue([
      for k, v in var.administrative_units : contains(["inline", "separate"], v.membership_management)
    ])
    error_message = "membership_management must be either inline or separate."
  }

  validation {
    condition = alltrue([
      for k, v in var.administrative_units : v.membership_management == "separate" ? length(v.members) == 0 : true
    ])
    error_message = "a separate-mode administrative unit must not set members; declare memberships in administrative_unit_members."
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

    # Administrative unit placement at creation: literal object ids, keys of administrative_units
    # defined in this call, or a mix of both.
    administrative_unit_ids  = optional(set(string))
    administrative_unit_keys = optional(set(string), [])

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

  validation {
    condition = alltrue([
      for k, v in var.groups : alltrue([for au in v.administrative_unit_keys : contains(keys(var.administrative_units), au)])
    ])
    error_message = "each administrative_unit_keys entry must reference a key of administrative_units."
  }

  # A unit that owns its member list inline would remove the group again on its next apply. The
  # nested conditional guards the index: && evaluates both operands, so an unknown key would error
  # here instead of failing the exists validation above.
  validation {
    condition = alltrue([
      for k, v in var.groups : alltrue([
        for au in v.administrative_unit_keys :
        contains(keys(var.administrative_units), au) ? !(var.administrative_units[au].membership_management == "inline" && length(var.administrative_units[au].members) > 0) : true
      ])
    ])
    error_message = "administrative_unit_keys cannot target a unit whose membership is owned inline (membership_management = \"inline\" with members set); use a separate-mode unit or drop its inline members."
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
