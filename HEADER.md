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
static or dynamic membership (with a choice of full or additive membership management), and PIM for
Groups (privileged access group eligibility and active assignment schedules, plus role management
policies). Part of the Libre DevOps identity set alongside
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
| PIM eligibility schedules | `PrivilegedEligibilitySchedule.ReadWrite.AzureADGroup` |
| PIM active assignment schedules | `PrivilegedAssignmentSchedule.ReadWrite.AzureADGroup` |
| PIM role management policies | `RoleManagementPolicy.ReadWrite.AzureADGroup` |

Microsoft 365 (Unified) groups additionally require at least one **user** owner (a service
principal cannot be the sole owner), and the `external_senders_allowed`,
`auto_subscribe_new_members`, `hide_from_address_lists` and `hide_from_outlook_clients` properties
can only be set when authenticating as a member user (a Microsoft Graph known issue).

## Examples

- [`examples/minimal`](./examples/minimal) - the smallest valid call: one security group.
- [`examples/complete`](./examples/complete) - both membership modes, and PIM for Groups behind an `enable_pim` flag.