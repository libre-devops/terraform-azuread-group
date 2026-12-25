# Active assignments in PIM for Groups that never end, which this module warns about. In an HCP Terraform
# or Terraform Enterprise policy set it checks every azuread_privileged_access_group_assignment_schedule
# in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    azuread = {
      source  = "hashicorp/azuread"
      version = ">= 3.0.0, < 4.0.0"
    }
  }
}

resource_policy "azuread_privileged_access_group_assignment_schedule" "active_assignment_expires" {
  enforcement_level = "advisory"

  locals {
    # What an assignment does not have reads back as an empty string.
    has_duration = attrs.duration != null && attrs.duration != ""

    # A plan does not know the date of a new permanent assignment. As text that is "(unknown)", which counts
    # as no date here and does not hold up the answer.
    has_end_date = core::contains(["", "(null)", "(unknown)"], core::valuetostring(attrs.expiration_date)) == false
  }

  enforce {
    # When only the apply knows the date of a new assignment, the plan does not know permanent_assignment
    # either, and the answer waits for the apply.
    condition     = core::anytrue([local.has_duration, local.has_end_date, attrs.permanent_assignment == false])
    error_message = "Set duration or expiration_date in place of permanent_assignment, or make the principal eligible, so that nobody stays in a privileged group for good. Ignore this for an emergency access account, which has to work without PIM."
  }
}
