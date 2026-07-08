# Minimal call: one security group, owned by the identity running Terraform. This is the smallest
# useful shape and applies with Group.ReadWrite.All (or an owner of the group).
data "azuread_client_config" "current" {}

module "group" {
  source = "../../"

  groups = {
    "sg-${var.short}-${terraform.workspace}-min" = {
      description = "Minimal example security group."
      owners      = [data.azuread_client_config.current.object_id]
    }
  }
}
