policytest {
  targets = ["azuread_group.policy.hcl"]
}

# The module has no default here: an assignment has to say how long it lasts.
resource "azuread_privileged_access_group_assignment_schedule" "with_a_duration" {
  attrs = {
    duration             = "P30D"
    expiration_date      = null
    permanent_assignment = null
  }
}

resource "azuread_privileged_access_group_assignment_schedule" "with_an_expiration_date" {
  attrs = {
    duration             = null
    expiration_date      = "2027-06-30T00:00:00Z"
    permanent_assignment = null
  }
}

# The provider refuses false without a duration or a date, so this one ends as well.
resource "azuread_privileged_access_group_assignment_schedule" "not_permanent" {
  attrs = {
    duration             = null
    expiration_date      = null
    permanent_assignment = false
  }
}

# An update from permanent to a date keeps permanent_assignment = true in the plan.
resource "azuread_privileged_access_group_assignment_schedule" "permanent_becomes_dated" {
  attrs = {
    duration             = ""
    expiration_date      = "2027-06-30T00:00:00Z"
    permanent_assignment = true
  }
}

resource "azuread_privileged_access_group_assignment_schedule" "permanent" {
  expect_failure = true
  attrs = {
    duration             = null
    expiration_date      = null
    permanent_assignment = true
  }
}

# The same assignment once it exists.
resource "azuread_privileged_access_group_assignment_schedule" "permanent_and_applied" {
  expect_failure = true
  attrs = {
    duration             = ""
    expiration_date      = ""
    permanent_assignment = true
  }
}
