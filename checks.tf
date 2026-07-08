# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They surface anti-patterns this module cannot express in the type system.

# Group display names are not unique in Entra, and two map entries resolving to the same display
# name is almost always a mistake. Catch it rather than create confusing duplicates.
check "no_duplicate_group_display_names" {
  assert {
    condition     = length(distinct([for k, v in var.groups : coalesce(v.display_name, k)])) == length(var.groups)
    error_message = "Two groups resolve to the same display_name. Give each group a distinct display name (or key)."
  }
}

# Standing privileged access is exactly what PIM exists to avoid: an ACTIVE assignment that never
# expires means the principal is always a privileged member. Prefer an eligible assignment (or a
# bounded active one) so access is just-in-time.
check "no_permanent_active_pim_assignment" {
  assert {
    condition = alltrue([
      for k, v in var.active_group_assignments : !coalesce(v.permanent_assignment, false)
    ])
    error_message = "An active PIM assignment is permanent (permanent_assignment = true). Standing privileged access defeats PIM; prefer an eligible assignment or a bounded duration."
  }
}

# A privileged access group should be a security group. Flag PIM targeting a group defined here
# that is not security enabled.
check "pim_target_is_security_group" {
  assert {
    condition = alltrue([
      for k, v in merge(var.eligible_group_assignments, var.active_group_assignments) :
      v.group_key == null ? true : (
        contains(keys(var.groups), v.group_key) ? var.groups[v.group_key].security_enabled : true
      )
    ])
    error_message = "A PIM assignment targets a group defined here that is not security enabled. Privileged access groups should be security groups."
  }
}
