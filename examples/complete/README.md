<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Two security groups showing both membership modes (inline, where Terraform owns the full member
list, and separate, where each membership is its own resource), each owned by and containing the
identity running Terraform. Setting `enable_pim = true` adds PIM for Groups: a role-assignable
privileged group, a group made eligible for it, an eligibility schedule, and a role management
policy. PIM is off by default because it behaves inconsistently in fully automated runs. Microsoft
365 groups are not exercised here because they require a user owner. Run it with `just e2e
complete`, which applies the stack then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azuread"></a> [azuread](#requirement\_azuread) | >= 3.0.0, < 4.0.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_azuread"></a> [azuread](#provider\_azuread) | >= 3.0.0, < 4.0.0 |

## Modules

| Name | Source | Version |
|------|--------|---------|
| <a name="module_groups"></a> [groups](#module\_groups) | ../../ | n/a |
| <a name="module_pim"></a> [pim](#module\_pim) | ../../ | n/a |
| <a name="module_pim_groups"></a> [pim\_groups](#module\_pim\_groups) | ../../ | n/a |
| <a name="module_role_assignment"></a> [role\_assignment](#module\_role\_assignment) | libre-devops/role-assignment/azuread | ~> 4.0 |

## Resources

| Name | Type |
|------|------|
| [azuread_client_config.current](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_au_member_object_id"></a> [au\_member\_object\_id](#input\_au\_member\_object\_id) | Object id of an existing user (or a group not managed by Terraform) to enrol in the<br/>separate-membership administrative unit as a standalone membership. Null by default: unit<br/>members must be users or groups, and an automated run has neither a deterministic user nor an<br/>unmanaged group to enrol. | `string` | `null` | no |
| <a name="input_enable_pim"></a> [enable\_pim](#input\_enable\_pim) | Whether to exercise the PIM-for-Groups surface (a role-assignable privileged group, an eligible<br/>group principal, an eligibility schedule, and a role management policy). Off by default: PIM<br/>for Groups behaves inconsistently in fully automated runs (policy auto-import, provisioning<br/>latency) and the core group surface should prove reliably first. Flip it on to exercise PIM in<br/>a tenant with the required schedule and policy permissions. | `bool` | `false` | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_administrative_unit_member_ids"></a> [administrative\_unit\_member\_ids](#output\_administrative\_unit\_member\_ids) | Standalone administrative unit membership ids (empty unless au\_member\_object\_id is set). |
| <a name="output_administrative_unit_object_ids"></a> [administrative\_unit\_object\_ids](#output\_administrative\_unit\_object\_ids) | Object ids of the created administrative units, keyed by unit name. |
| <a name="output_administrative_unit_role_member_ids"></a> [administrative\_unit\_role\_member\_ids](#output\_administrative\_unit\_role\_member\_ids) | Scoped directory role membership ids, keyed by logical name. |
| <a name="output_eligible_assignment_schedule_ids"></a> [eligible\_assignment\_schedule\_ids](#output\_eligible\_assignment\_schedule\_ids) | Eligible PIM assignment schedule ids (empty unless enable\_pim is set). |
| <a name="output_group_object_ids"></a> [group\_object\_ids](#output\_group\_object\_ids) | Object ids of all created groups (core plus PIM), keyed by group name. |
| <a name="output_groups"></a> [groups](#output\_groups) | Useful attributes of the core groups. |
| <a name="output_role_management_policy_ids"></a> [role\_management\_policy\_ids](#output\_role\_management\_policy\_ids) | Role management policy ids (empty unless enable\_pim is set). |
<!-- END_TF_DOCS -->
