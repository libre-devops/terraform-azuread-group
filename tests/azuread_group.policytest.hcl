policytest {
  targets = ["azuread_group.policy.hcl"]
}

# The module has no default here: an assignment has to say how long it lasts.
resource "azuread_privileged_access_group_assignment_schedule" "with_a_duration" {
  attrs = {
    duration             = "P30D"
    permanent_assignment = null
  }
}

# With an expiration_date, Entra ID reports permanent_assignment as false.
resource "azuread_privileged_access_group_assignment_schedule" "with_an_expiration_date" {
  attrs = {
    duration             = null
    permanent_assignment = false
  }
}

resource "azuread_privileged_access_group_assignment_schedule" "permanent" {
  expect_failure = true
  attrs = {
    duration             = null
    permanent_assignment = true
  }
}

# The same assignment once it exists.
resource "azuread_privileged_access_group_assignment_schedule" "permanent_and_applied" {
  expect_failure = true
  attrs = {
    duration             = ""
    permanent_assignment = true
  }
}
