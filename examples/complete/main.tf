# Complete call. The core (module.groups) is two security groups showing both membership modes
# (inline and separate), each owned by and containing the identity running Terraform, plus two
# administrative units: the inline group is created inside one unit (administrative_unit_keys), and
# the second unit is separate-membership with a directory role (User Administrator, activated
# through the role-assignment module) scoped to it for the running identity. When enable_pim is
# set, module.pim_groups adds a role-assignable privileged group and a group made eligible for it,
# and module.pim adds the eligibility schedule and role management policy.
#
# Microsoft 365 (Unified) groups are supported by the module but are not exercised here: a Microsoft
# 365 group requires at least one USER owner, which a service principal cannot satisfy. Inline
# administrative unit membership (the unit owning its member list) is likewise supported but not
# exercised: unit members must be users or groups, and an automated run has neither a deterministic
# user nor an unmanaged group to enrol. Set au_member_object_id to exercise the standalone
# membership path. See the module tests for both shapes.
data "azuread_client_config" "current" {}

locals {
  prefix    = "sg-${var.short}-${terraform.workspace}-cmp"
  au_prefix = "au-${var.short}-${terraform.workspace}-cmp"

  base_groups = {
    "${local.prefix}-inline" = {
      description              = "Inline-membership security group: Terraform owns the full member list. Created inside the placement administrative unit."
      owners                   = [data.azuread_client_config.current.object_id]
      members                  = [data.azuread_client_config.current.object_id]
      membership_management    = "inline"
      visibility               = "Private"
      administrative_unit_keys = ["${local.au_prefix}-placement"]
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

# Activates the built-in User Administrator role so it can be scoped to an administrative unit
# below. Activation is idempotent and tenant-wide; destroy is a no-op (roles cannot be deactivated).
module "role_assignment" {
  source  = "libre-devops/role-assignment/azuread"
  version = "~> 4.0"

  activated_directory_roles = {
    user-administrator = {
      template_id = "fe930be7-5e62-47db-91af-98c3a49a38b1"
    }
  }
}

module "groups" {
  source = "../../"

  administrative_units = {
    "${local.au_prefix}-placement" = {
      description = "Unit the inline group is created inside, via the group's administrative_unit_keys."
    }
    "${local.au_prefix}-members" = {
      description               = "Separate-membership unit: memberships are standalone resources, other members are left alone."
      membership_management     = "separate"
      hidden_membership_enabled = true
    }
  }

  # Standalone membership of the separate-mode unit, gated because it needs a real user object id
  # (the same for/if pattern as the PIM gate below keeps the map type consistent when empty).
  administrative_unit_members = {
    for k, v in {
      example-user = {
        administrative_unit_key = "${local.au_prefix}-members"
        member_object_id        = var.au_member_object_id
      }
    } : k => v if var.au_member_object_id != null
  }

  # The running identity can administer users only within the members unit, not tenant-wide.
  administrative_unit_role_members = {
    scoped-user-administrator = {
      administrative_unit_key = "${local.au_prefix}-members"
      role_object_id          = module.role_assignment.activated_directory_role_object_ids["user-administrator"]
      member_object_id        = data.azuread_client_config.current.object_id
    }
  }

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
