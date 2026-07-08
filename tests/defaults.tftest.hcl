# Plan-time tests for the module. The azuread provider is mocked, so no credentials and no cloud
# calls are needed:
#   terraform init -backend=false && terraform test

mock_provider "azuread" {}

variables {
  groups = {
    inline-grp = {
      security_enabled      = true
      members               = ["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"]
      membership_management = "inline"
    }
    separate-grp = {
      security_enabled      = true
      members               = ["33333333-3333-3333-3333-333333333333", "44444444-4444-4444-4444-444444444444"]
      membership_management = "separate"
    }
    m365 = {
      security_enabled = true
      mail_enabled     = true
      mail_nickname    = "m365grp"
      types            = ["Unified"]
    }
    pim-grp = {
      security_enabled   = true
      assignable_to_role = true
    }
  }

  eligible_group_assignments = {
    elig = { group_key = "pim-grp", principal_id = "55555555-5555-5555-5555-555555555555", assignment_type = "member", duration = "P30D" }
  }

  active_group_assignments = {
    act = { group_key = "pim-grp", principal_id = "66666666-6666-6666-6666-666666666666", assignment_type = "member", duration = "P30D" }
  }

  role_management_policies = {
    pol = { group_key = "pim-grp", role_id = "member", eligible_assignment_rules = { expiration_required = false } }
  }
}

run "membership_modes_pick_the_right_resources" {
  command = plan

  assert {
    condition     = length(azuread_group.this) == 3
    error_message = "Inline-mode groups (inline-grp, m365, pim-grp) should use azuread_group."
  }

  assert {
    condition     = length(azuread_group_without_members.this) == 1
    error_message = "Separate-mode groups should use azuread_group_without_members."
  }

  assert {
    condition     = length(azuread_group_member.this) == 2
    error_message = "Separate-mode members should each be a standalone azuread_group_member."
  }
}

run "pim_resources_are_created" {
  command = plan

  assert {
    condition     = length(azuread_privileged_access_group_eligibility_schedule.this) == 1
    error_message = "An eligibility schedule should be created per eligible_group_assignments entry."
  }

  assert {
    condition     = length(azuread_privileged_access_group_assignment_schedule.this) == 1
    error_message = "An assignment schedule should be created per active_group_assignments entry."
  }

  assert {
    condition     = length(azuread_group_role_management_policy.this) == 1
    error_message = "A role management policy should be created per role_management_policies entry."
  }
}

run "invalid_membership_management_is_rejected" {
  command = plan

  variables {
    groups = {
      bad = { security_enabled = true, membership_management = "nonsense" }
    }
  }

  expect_failures = [var.groups]
}

run "group_needs_security_or_mail" {
  command = plan

  variables {
    groups = {
      bad = { security_enabled = false, mail_enabled = false }
    }
  }

  expect_failures = [var.groups]
}

run "dynamic_membership_conflicts_with_static_members" {
  command = plan

  variables {
    groups = {
      bad = {
        security_enabled   = true
        types              = ["DynamicMembership"]
        members            = ["11111111-1111-1111-1111-111111111111"]
        dynamic_membership = { enabled = true, rule = "user.department -eq \"Sales\"" }
      }
    }
  }

  expect_failures = [var.groups]
}

run "mail_enabled_needs_unified_and_nickname" {
  command = plan

  variables {
    groups = {
      bad = { security_enabled = true, mail_enabled = true }
    }
  }

  expect_failures = [var.groups]
}

run "pim_group_reference_must_be_exactly_one" {
  command = plan

  variables {
    groups                   = { g = { security_enabled = true } }
    active_group_assignments = {}
    role_management_policies = {}
    eligible_group_assignments = {
      bad = {
        group_key       = "g"
        group_id        = "77777777-7777-7777-7777-777777777777"
        principal_id    = "55555555-5555-5555-5555-555555555555"
        assignment_type = "member"
        duration        = "P30D"
      }
    }
  }

  expect_failures = [var.eligible_group_assignments]
}
