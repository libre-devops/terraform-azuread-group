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
