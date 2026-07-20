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
    au-placed-grp = {
      security_enabled         = true
      administrative_unit_keys = ["separate-au"]
      administrative_unit_ids  = ["88888888-8888-8888-8888-888888888888"]
    }
  }

  administrative_units = {
    inline-au = {
      description = "Inline membership: the unit owns the full member list."
      members     = ["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"]
    }
    separate-au = {
      description           = "Separate membership: standalone member resources."
      membership_management = "separate"
    }
  }

  administrative_unit_members = {
    user-a = {
      administrative_unit_key = "separate-au"
      member_object_id        = "33333333-3333-3333-3333-333333333333"
    }
    user-b = {
      administrative_unit_key = "separate-au"
      member_object_id        = "44444444-4444-4444-4444-444444444444"
    }
  }

  administrative_unit_role_members = {
    scoped-role = {
      administrative_unit_key = "separate-au"
      role_object_id          = "99999999-9999-9999-9999-999999999999"
      member_object_id        = "55555555-5555-5555-5555-555555555555"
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
    condition     = length(azuread_group.this) == 4
    error_message = "Inline-mode groups (inline-grp, m365, pim-grp, au-placed-grp) should use azuread_group."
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

run "administrative_unit_resources_are_created" {
  command = plan

  variables {
    administrative_unit_role_members = {
      scoped-role = {
        administrative_unit_key = "separate-au"
        role_object_id          = "99999999-9999-9999-9999-999999999999"
        member_object_id        = "55555555-5555-5555-5555-555555555555"
      }
      scoped-role-by-group-key = {
        administrative_unit_key = "separate-au"
        role_object_id          = "99999999-9999-9999-9999-999999999999"
        member_group_key        = "separate-grp"
      }
    }
  }

  assert {
    condition     = length(azuread_administrative_unit.this) == 2
    error_message = "An administrative unit should be created per administrative_units entry."
  }

  assert {
    condition     = azuread_administrative_unit.this["inline-au"].members == toset(["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"])
    error_message = "An inline-mode administrative unit should own its full member list."
  }

  assert {
    condition     = length(azuread_administrative_unit_member.this) == 2
    error_message = "Each administrative_unit_members entry should be a standalone azuread_administrative_unit_member."
  }

  assert {
    condition     = length(azuread_administrative_unit_role_member.this) == 2
    error_message = "A scoped role member should be created per administrative_unit_role_members entry, whether the member is an object id or a group key."
  }
}

run "invalid_administrative_unit_membership_management_is_rejected" {
  command = plan

  variables {
    administrative_units = {
      bad = { membership_management = "nonsense" }
    }
    administrative_unit_members      = {}
    administrative_unit_role_members = {}
    groups                           = {}
  }

  expect_failures = [var.administrative_units]
}

run "separate_administrative_unit_cannot_set_members" {
  command = plan

  variables {
    administrative_units = {
      bad = {
        membership_management = "separate"
        members               = ["11111111-1111-1111-1111-111111111111"]
      }
    }
    administrative_unit_members      = {}
    administrative_unit_role_members = {}
    groups                           = {}
  }

  expect_failures = [var.administrative_units]
}

run "administrative_unit_member_cannot_target_inline_owned_unit" {
  command = plan

  variables {
    administrative_units = {
      au = { members = ["11111111-1111-1111-1111-111111111111"] }
    }
    administrative_unit_members = {
      bad = {
        administrative_unit_key = "au"
        member_object_id        = "33333333-3333-3333-3333-333333333333"
      }
    }
    administrative_unit_role_members = {}
    groups                           = {}
    eligible_group_assignments       = {}
    active_group_assignments         = {}
    role_management_policies         = {}
  }

  expect_failures = [var.administrative_unit_members]
}

run "administrative_unit_member_key_must_exist" {
  command = plan

  variables {
    administrative_units = {}
    administrative_unit_members = {
      bad = {
        administrative_unit_key = "missing-au"
        member_object_id        = "33333333-3333-3333-3333-333333333333"
      }
    }
    administrative_unit_role_members = {}
    groups                           = {}
    eligible_group_assignments       = {}
    active_group_assignments         = {}
    role_management_policies         = {}
  }

  expect_failures = [var.administrative_unit_members]
}

run "group_administrative_unit_key_must_exist" {
  command = plan

  variables {
    administrative_units             = {}
    administrative_unit_members      = {}
    administrative_unit_role_members = {}
    groups = {
      bad = {
        security_enabled         = true
        administrative_unit_keys = ["missing-au"]
      }
    }
  }

  expect_failures = [var.groups]
}

run "group_cannot_be_placed_in_inline_owned_unit" {
  command = plan

  variables {
    administrative_units = {
      au = { members = ["11111111-1111-1111-1111-111111111111"] }
    }
    administrative_unit_members      = {}
    administrative_unit_role_members = {}
    groups = {
      bad = {
        security_enabled         = true
        administrative_unit_keys = ["au"]
      }
    }
  }

  expect_failures = [var.groups]
}

run "role_member_needs_exactly_one_unit_reference" {
  command = plan

  variables {
    administrative_units = {
      au = { membership_management = "separate" }
    }
    administrative_unit_members = {}
    administrative_unit_role_members = {
      bad = {
        administrative_unit_key = "au"
        administrative_unit_id  = "77777777-7777-7777-7777-777777777777"
        role_object_id          = "99999999-9999-9999-9999-999999999999"
        member_object_id        = "55555555-5555-5555-5555-555555555555"
      }
    }
    groups                     = {}
    eligible_group_assignments = {}
    active_group_assignments   = {}
    role_management_policies   = {}
  }

  expect_failures = [var.administrative_unit_role_members]
}

run "invalid_membership_management_is_rejected" {
  command = plan

  variables {
    administrative_unit_members = {}
    groups = {
      bad = { security_enabled = true, membership_management = "nonsense" }
    }
  }

  expect_failures = [var.groups]
}

run "group_needs_security_or_mail" {
  command = plan

  variables {
    administrative_unit_members = {}
    groups = {
      bad = { security_enabled = false, mail_enabled = false }
    }
  }

  expect_failures = [var.groups]
}

run "dynamic_membership_conflicts_with_static_members" {
  command = plan

  variables {
    administrative_unit_members = {}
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
    administrative_unit_members = {}
    groups = {
      bad = { security_enabled = true, mail_enabled = true }
    }
  }

  expect_failures = [var.groups]
}

run "pim_group_reference_must_be_exactly_one" {
  command = plan

  variables {
    administrative_unit_members = {}
    groups                      = { g = { security_enabled = true } }
    active_group_assignments    = {}
    role_management_policies    = {}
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
