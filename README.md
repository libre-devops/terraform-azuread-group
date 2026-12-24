<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure AD Group

Create and manage Microsoft Entra (Azure AD) groups: security and Microsoft 365 groups, owners,
static or dynamic membership (with a choice of full or additive membership management), PIM for
Groups (privileged access group eligibility and active assignment schedules, plus role management
policies), and administrative units (creation, membership, group placement, and directory roles
scoped to a unit). Part of the Libre DevOps identity set alongside
[terraform-azuread-service-principal](https://github.com/libre-devops/terraform-azuread-service-principal)
and
[terraform-azuread-role-assignment](https://github.com/libre-devops/terraform-azuread-role-assignment).

[![CI](https://github.com/libre-devops/terraform-azuread-group/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azuread-group/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azuread-group?sort=semver&label=release)](https://github.com/libre-devops/terraform-azuread-group/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azuread-group)](./LICENSE)

---

## Usage

```hcl
module "group" {
  source  = "libre-devops/group/azuread"
  version = "~> 4.0"

  groups = {
    "sg-ldo-platform-admins" = {
      description = "Platform administrators."
      members     = ["00000000-0000-0000-0000-000000000000"] # user, group or SP object ids
    }
  }
}
```

## Membership management

Each group chooses how Terraform owns its membership with `membership_management`:

- `inline` (default): members are set on the group (`azuread_group`). Terraform owns the full list.
- `separate`: the group is created without a member list (`azuread_group_without_members`) and each
  member is a standalone `azuread_group_member`. Terraform owns only those memberships and leaves
  any others alone. Use this when membership is co-managed outside Terraform.

## Administrative units

`administrative_units` creates units, keyed like groups (the key is the default display name), with
the same `membership_management` choice: `inline` (the unit owns its full member list; members must
be users or groups by object id) or `separate` (membership left unmanaged on the unit, with each
membership a standalone entry in `administrative_unit_members`).

Place a group defined in the same call inside a unit with the group's `administrative_unit_keys`
(or literal ids via `administrative_unit_ids`); the group is then created directly in the unit and
the group resource owns the placement. Do NOT instead list a Terraform-managed group as a unit
member: the azuread group resources read unit membership back onto the group, so the group's own
plan would keep trying to remove it again. Validation blocks the equivalent trap of placing a group
into a unit that owns its member list inline.

`administrative_unit_role_members` grants directory roles scoped to a unit (administration over the
unit's members only). `role_object_id` is the object id of an ACTIVATED directory role, for example
the `activated_directory_role_object_ids` output of
[terraform-azuread-role-assignment](https://github.com/libre-devops/terraform-azuread-role-assignment);
the member can be a user, group (including one defined in the call, via `member_group_key`) or
service principal.

## PIM for Groups

`eligible_group_assignments`, `active_group_assignments` and `role_management_policies` drive PIM
for Groups. A check block flags a permanent active assignment (standing privileged access, the
anti-pattern PIM exists to remove) and a PIM target that is not a security group.

## Minimum permissions

Grant the running principal only what the features you use require (all as Microsoft Graph
application permissions, admin-consented):

| Feature | Minimum permission |
|---|---|
| Groups and membership (security or M365) | `Group.ReadWrite.All` (or `Directory.ReadWrite.All`), plus `GroupMember.ReadWrite.All` for the separate membership mode |
| Role-assignable groups (`assignable_to_role = true`) | additionally `RoleManagement.ReadWrite.Directory` |
| Owners that are user principals | additionally `User.Read.All` (or `Directory.Read.All`) |
| Administrative units and membership | `AdministrativeUnit.ReadWrite.All` (specifically: Graph returns 403 for unit creation under `Directory.ReadWrite.All` alone, despite the provider docs listing it) |
| Directory roles scoped to a unit | additionally `RoleManagement.ReadWrite.Directory` |
| PIM eligibility schedules | `PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup` |
| PIM active assignment schedules | `PrivilegedAssignmentSchedule.ReadWrite.AzureADGroup` |
| PIM role management policies | `RoleManagementPolicy.ReadWrite.AzureADGroup` |

Microsoft 365 (Unified) groups additionally require at least one **user** owner (a service
principal cannot be the sole owner), and the `external_senders_allowed`,
`auto_subscribe_new_members`, `hide_from_address_lists` and `hide_from_outlook_clients` properties
can only be set when authenticating as a member user (a Microsoft Graph known issue).

## Examples

- [`examples/minimal`](./examples/minimal) - the smallest valid call: one security group.
- [`examples/complete`](./examples/complete) - both membership modes, administrative units (group
  placement and a scoped User Administrator role via the role-assignment module), and PIM for
  Groups behind an `enable_pim` flag.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `active_assignment_expires` | `azuread_privileged_access_group_assignment_schedule` | Set duration or `expiration_date` in place of `permanent_assignment`, or make the principal eligible, so that nobody stays in a privileged group for good. Ignore this for an emergency access account, which has to work without PIM. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0, < 2.0.0 |
| <a name="requirement_azuread"></a> [azuread](#requirement\_azuread) | >= 3.0.0, < 4.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azuread"></a> [azuread](#provider\_azuread) | >= 3.0.0, < 4.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azuread_administrative_unit.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/administrative_unit) | resource |
| [azuread_administrative_unit_member.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/administrative_unit_member) | resource |
| [azuread_administrative_unit_role_member.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/administrative_unit_role_member) | resource |
| [azuread_group.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group) | resource |
| [azuread_group_member.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group_member) | resource |
| [azuread_group_role_management_policy.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group_role_management_policy) | resource |
| [azuread_group_without_members.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/group_without_members) | resource |
| [azuread_privileged_access_group_assignment_schedule.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/privileged_access_group_assignment_schedule) | resource |
| [azuread_privileged_access_group_eligibility_schedule.this](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/resources/privileged_access_group_eligibility_schedule) | resource |
| [azuread_client_config.current](https://registry.terraform.io/providers/hashicorp/azuread/latest/docs/data-sources/client_config) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_active_group_assignments"></a> [active\_group\_assignments](#input\_active\_group\_assignments) | Active PIM assignments to a privileged access group (azuread\_privileged\_access\_group\_assignment\_schedule),<br/>keyed by a stable logical name. Grants an active (already effective) membership or ownership.<br/>Same reference and duration rules as eligible\_group\_assignments. | <pre>map(object({<br/>    group_key            = optional(string)<br/>    group_id             = optional(string)<br/>    principal_id         = string<br/>    assignment_type      = optional(string, "member")<br/>    justification        = optional(string)<br/>    ticket_number        = optional(string)<br/>    ticket_system        = optional(string)<br/>    start_date           = optional(string)<br/>    expiration_date      = optional(string)<br/>    duration             = optional(string)<br/>    permanent_assignment = optional(bool)<br/>  }))</pre> | `{}` | no |
| <a name="input_administrative_unit_members"></a> [administrative\_unit\_members](#input\_administrative\_unit\_members) | Standalone administrative unit memberships (azuread\_administrative\_unit\_member) for<br/>separate-mode administrative units, keyed by a stable logical name. Provide the target unit<br/>with exactly one of administrative\_unit\_key (a key of administrative\_units) or<br/>administrative\_unit\_id, and member\_object\_id of a user or group (service principals cannot be<br/>administrative unit members).<br/><br/>member\_object\_id should be a user or a group NOT managed by Terraform: the azuread group<br/>resources read administrative unit membership back onto the group, so adding a group this way<br/>leaves that group's own plan trying to remove it again. Place a group defined in this call with<br/>its administrative\_unit\_keys instead. | <pre>map(object({<br/>    administrative_unit_key = optional(string)<br/>    administrative_unit_id  = optional(string)<br/>    member_object_id        = string<br/>  }))</pre> | `{}` | no |
| <a name="input_administrative_unit_role_members"></a> [administrative\_unit\_role\_members](#input\_administrative\_unit\_role\_members) | Directory roles scoped to an administrative unit (azuread\_administrative\_unit\_role\_member),<br/>keyed by a stable logical name. Grants a principal the given directory role over the members of<br/>the unit only. role\_object\_id is the object id of an ACTIVATED directory role (for example the<br/>activated\_directory\_role\_object\_ids output of terraform-azuread-role-assignment), not the role<br/>template id. Provide the target unit with exactly one of administrative\_unit\_key or<br/>administrative\_unit\_id, and the member with exactly one of member\_group\_key or member\_object\_id<br/>(users, groups and service principals are all valid role members). | <pre>map(object({<br/>    administrative_unit_key = optional(string)<br/>    administrative_unit_id  = optional(string)<br/>    role_object_id          = string<br/>    member_group_key        = optional(string)<br/>    member_object_id        = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_administrative_units"></a> [administrative\_units](#input\_administrative\_units) | Map of Entra (Azure AD) administrative units to create, keyed by a stable logical name (the key<br/>is the default display name).<br/><br/>Membership is controlled by membership\_management, mirroring groups:<br/>  - "inline"   (default): members (users or groups, by object id) are set on the unit itself<br/>                          and Terraform owns the full member list. Note that placing a<br/>                          Terraform-managed group this way causes a persistent diff on that<br/>                          group's administrative\_unit\_ids; prefer the group's<br/>                          administrative\_unit\_keys for groups defined in this call.<br/>  - "separate":           the unit is created with membership unmanaged and each membership is<br/>                          a standalone entry in administrative\_unit\_members. Terraform owns<br/>                          only those memberships and leaves any others alone. | <pre>map(object({<br/>    display_name              = optional(string)<br/>    description               = optional(string)<br/>    hidden_membership_enabled = optional(bool)<br/>    prevent_duplicate_names   = optional(bool, true)<br/>    members                   = optional(set(string), [])<br/>    membership_management     = optional(string, "inline")<br/>  }))</pre> | `{}` | no |
| <a name="input_eligible_group_assignments"></a> [eligible\_group\_assignments](#input\_eligible\_group\_assignments) | Eligible PIM assignments to a privileged access group (azuread\_privileged\_access\_group\_eligibility\_schedule),<br/>keyed by a stable logical name. Makes a principal ELIGIBLE to activate membership or ownership<br/>of the group. principal\_id must be a user or a group (not a service principal). Provide the<br/>target group with exactly one of group\_key or group\_id, and at least one of expiration\_date,<br/>duration or permanent\_assignment. | <pre>map(object({<br/>    group_key            = optional(string)<br/>    group_id             = optional(string)<br/>    principal_id         = string<br/>    assignment_type      = optional(string, "member")<br/>    justification        = optional(string)<br/>    ticket_number        = optional(string)<br/>    ticket_system        = optional(string)<br/>    start_date           = optional(string)<br/>    expiration_date      = optional(string)<br/>    duration             = optional(string)<br/>    permanent_assignment = optional(bool)<br/>  }))</pre> | `{}` | no |
| <a name="input_groups"></a> [groups](#input\_groups) | Map of Entra (Azure AD) groups to create, keyed by a stable logical name (the key is the<br/>default display name). Each group can be a security group and/or a Microsoft 365 (Unified)<br/>group, with owners and membership.<br/><br/>Membership is controlled by membership\_management:<br/>  - "inline"   (default): members are set on the group itself (azuread\_group). Terraform owns<br/>                          the full member list.<br/>  - "separate":           the group is created without a member list (azuread\_group\_without\_members)<br/>                          and each member is a standalone azuread\_group\_member. Terraform owns<br/>                          only those specific memberships and leaves any others alone. This is<br/>                          the safe pattern when membership is also managed outside Terraform.<br/><br/>The external\_senders\_allowed, auto\_subscribe\_new\_members, hide\_from\_address\_lists and<br/>hide\_from\_outlook\_clients properties are a known Microsoft Graph issue: they can only be set<br/>when authenticating as a member user, not as a service principal. Leave them null in CI. | <pre>map(object({<br/>    display_name            = optional(string)<br/>    description             = optional(string)<br/>    security_enabled        = optional(bool, true)<br/>    mail_enabled            = optional(bool, false)<br/>    mail_nickname           = optional(string)<br/>    types                   = optional(set(string), [])<br/>    assignable_to_role      = optional(bool)<br/>    behaviors               = optional(set(string))<br/>    theme                   = optional(string)<br/>    visibility              = optional(string)<br/>    provisioning_options    = optional(set(string))<br/>    prevent_duplicate_names = optional(bool, true)<br/>    onpremises_group_type   = optional(string)<br/>    writeback_enabled       = optional(bool)<br/><br/>    # Administrative unit placement at creation: literal object ids, keys of administrative_units<br/>    # defined in this call, or a mix of both.<br/>    administrative_unit_ids  = optional(set(string))<br/>    administrative_unit_keys = optional(set(string), [])<br/><br/>    dynamic_membership = optional(object({<br/>      enabled = bool<br/>      rule    = string<br/>    }))<br/><br/>    owners                = optional(set(string), [])<br/>    members               = optional(set(string), [])<br/>    membership_management = optional(string, "inline")<br/><br/>    # User-authentication-only properties (see the note above); leave null under a service principal.<br/>    external_senders_allowed   = optional(bool)<br/>    auto_subscribe_new_members = optional(bool)<br/>    hide_from_address_lists    = optional(bool)<br/>    hide_from_outlook_clients  = optional(bool)<br/>  }))</pre> | `{}` | no |
| <a name="input_role_management_policies"></a> [role\_management\_policies](#input\_role\_management\_policies) | PIM role management policies for a group (azuread\_group\_role\_management\_policy), keyed by a<br/>stable logical name. Entra creates these policies automatically for a PIM-managed group, so the<br/>resource adopts and updates the existing policy. Provide the target group with exactly one of<br/>group\_key or group\_id, and role\_id of member or owner. | <pre>map(object({<br/>    group_key = optional(string)<br/>    group_id  = optional(string)<br/>    role_id   = string<br/><br/>    activation_rules = optional(object({<br/>      maximum_duration                                   = optional(string)<br/>      require_approval                                   = optional(bool)<br/>      require_justification                              = optional(bool)<br/>      require_multifactor_authentication                 = optional(bool)<br/>      require_ticket_info                                = optional(bool)<br/>      required_conditional_access_authentication_context = optional(string)<br/>      approval_stage = optional(object({<br/>        primary_approvers = list(object({<br/>          object_id = string<br/>          type      = string<br/>        }))<br/>      }))<br/>    }))<br/><br/>    active_assignment_rules = optional(object({<br/>      expiration_required                = optional(bool)<br/>      expire_after                       = optional(string)<br/>      require_justification              = optional(bool)<br/>      require_multifactor_authentication = optional(bool)<br/>      require_ticket_info                = optional(bool)<br/>    }))<br/><br/>    eligible_assignment_rules = optional(object({<br/>      expiration_required = optional(bool)<br/>      expire_after        = optional(string)<br/>    }))<br/><br/>    notification_rules = optional(object({<br/>      active_assignments = optional(object({<br/>        admin_notifications    = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>        approver_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>        assignee_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>      }))<br/>      eligible_activations = optional(object({<br/>        admin_notifications    = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>        approver_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>        assignee_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>      }))<br/>      eligible_assignments = optional(object({<br/>        admin_notifications    = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>        approver_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>        assignee_notifications = optional(object({ notification_level = string, default_recipients = bool, additional_recipients = optional(list(string)) }))<br/>      }))<br/>    }))<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_active_assignment_schedule_ids"></a> [active\_assignment\_schedule\_ids](#output\_active\_assignment\_schedule\_ids) | Map of active PIM assignment key to its request id and provisioning status. |
| <a name="output_administrative_unit_ids_zipmap"></a> [administrative\_unit\_ids\_zipmap](#output\_administrative\_unit\_ids\_zipmap) | Map of administrative unit key to an object of its name and object id, for easy composition. |
| <a name="output_administrative_unit_member_ids"></a> [administrative\_unit\_member\_ids](#output\_administrative\_unit\_member\_ids) | Map of standalone administrative unit membership key to its resource id. |
| <a name="output_administrative_unit_object_ids"></a> [administrative\_unit\_object\_ids](#output\_administrative\_unit\_object\_ids) | Map of administrative unit key to object id. |
| <a name="output_administrative_unit_role_member_ids"></a> [administrative\_unit\_role\_member\_ids](#output\_administrative\_unit\_role\_member\_ids) | Map of administrative unit scoped role membership key to its resource id. |
| <a name="output_administrative_units"></a> [administrative\_units](#output\_administrative\_units) | Map of administrative unit key to its useful attributes. |
| <a name="output_eligible_assignment_schedule_ids"></a> [eligible\_assignment\_schedule\_ids](#output\_eligible\_assignment\_schedule\_ids) | Map of eligible PIM assignment key to its request id and provisioning status. |
| <a name="output_group_ids_zipmap"></a> [group\_ids\_zipmap](#output\_group\_ids\_zipmap) | Map of group key to an object of its name and object id, for easy composition. |
| <a name="output_group_object_ids"></a> [group\_object\_ids](#output\_group\_object\_ids) | Map of group key to object id, across both inline and separate membership modes. |
| <a name="output_groups"></a> [groups](#output\_groups) | Map of group key to its useful attributes, across both membership modes. |
| <a name="output_role_management_policy_ids"></a> [role\_management\_policy\_ids](#output\_role\_management\_policy\_ids) | Map of role management policy key to the policy id. |
<!-- END_TF_DOCS -->
