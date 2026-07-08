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

## Resources

| Name | Type |
|------|------|
| [azuread_client_config.current](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_enable_pim"></a> [enable\_pim](#input\_enable\_pim) | Whether to exercise the PIM-for-Groups surface (a role-assignable privileged group, an eligible<br/>group principal, an eligibility schedule, and a role management policy). Off by default: PIM<br/>for Groups behaves inconsistently in fully automated runs (policy auto-import, provisioning<br/>latency) and the core group surface should prove reliably first. Flip it on to exercise PIM in<br/>a tenant with the required schedule and policy permissions. | `bool` | `false` | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_eligible_assignment_schedule_ids"></a> [eligible\_assignment\_schedule\_ids](#output\_eligible\_assignment\_schedule\_ids) | Eligible PIM assignment schedule ids (empty unless enable\_pim is set). |
| <a name="output_group_object_ids"></a> [group\_object\_ids](#output\_group\_object\_ids) | Object ids of all created groups (core plus PIM), keyed by group name. |
| <a name="output_groups"></a> [groups](#output\_groups) | Useful attributes of the core groups. |
| <a name="output_role_management_policy_ids"></a> [role\_management\_policy\_ids](#output\_role\_management\_policy\_ids) | Role management policy ids (empty unless enable\_pim is set). |
<!-- END_TF_DOCS -->
