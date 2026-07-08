# Complete call. The core (module.groups) is two security groups showing both membership modes
# (inline and separate), each owned by and containing the identity running Terraform. When
# enable_pim is set, module.pim_groups adds a role-assignable privileged group and a group made
# eligible for it, and module.pim adds the eligibility schedule and role management policy.
#
# Microsoft 365 (Unified) groups are supported by the module but are not exercised here: a Microsoft
# 365 group requires at least one USER owner, which a service principal cannot satisfy. See the
# module tests for the Microsoft 365 shape.
data "azuread_client_config" "current" {}

locals {
  prefix = "sg-${var.short}-${terraform.workspace}-cmp"

  base_groups = {
    "${local.prefix}-inline" = {
      description           = "Inline-membership security group: Terraform owns the full member list."
      owners                = [data.azuread_client_config.current.object_id]
      members               = [data.azuread_client_config.current.object_id]
      membership_management = "inline"
      visibility            = "Private"
    }
    "${local.prefix}-separate" = {
      description           = "Separate-membership security group: memberships are standalone resources."
      owners                = [data.azuread_client_config.current.object_id]
      members               = [data.azuread_client_config.current.object_id]
      membership_management = "separate"
    }
  }

  # Homogeneous shape so the for/if below yields a clean map type when gated.
  pim_group_defs = {
    "${local.prefix}-pim" = {
      description        = "Role-assignable privileged access group (managed by PIM)."
      owners             = [data.azuread_client_config.current.object_id]
      assignable_to_role = true
    }
    "${local.prefix}-eligible" = {
      description        = "Group made eligible to activate membership of the privileged group."
      owners             = [data.azuread_client_config.current.object_id]
      assignable_to_role = false
    }
  }
}

module "groups" {
  source = "../../"

  groups = local.base_groups
}

# PIM groups, created only when enable_pim. A for/if expression keeps the type consistent whether
# or not the entries are present (a bare ternary against {} would be a type mismatch).
module "pim_groups" {
  source = "../../"

  groups = { for k, v in local.pim_group_defs : k => v if var.enable_pim }
}

# PIM schedules and policy, referencing the PIM groups above by object id.
module "pim" {
  source = "../../"

  eligible_group_assignments = {
    for k, v in {
      eligible-member = {
        group_id        = try(module.pim_groups.group_object_ids["${local.prefix}-pim"], null)
        principal_id    = try(module.pim_groups.group_object_ids["${local.prefix}-eligible"], null)
        assignment_type = "member"
        duration        = "P30D"
        justification   = "Example eligibility for the privileged access group."
      }
    } : k => v if var.enable_pim
  }

  role_management_policies = {
    for k, v in {
      member-policy = {
        group_id                  = try(module.pim_groups.group_object_ids["${local.prefix}-pim"], null)
        role_id                   = "member"
        eligible_assignment_rules = { expiration_required = false }
        active_assignment_rules   = { expire_after = "P365D" }
        activation_rules = {
          maximum_duration      = "PT8H"
          require_justification = true
        }
      }
    } : k => v if var.enable_pim
  }
}
