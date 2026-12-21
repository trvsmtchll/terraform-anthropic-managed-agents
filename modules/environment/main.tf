locals {
  has_packages = length(concat(
    var.packages.apt, var.packages.npm, var.packages.pip,
    var.packages.gem, var.packages.go, var.packages.cargo,
  )) > 0

  package_config = local.has_packages ? {
    apt   = length(var.packages.apt) > 0 ? var.packages.apt : null
    npm   = length(var.packages.npm) > 0 ? var.packages.npm : null
    pip   = length(var.packages.pip) > 0 ? var.packages.pip : null
    gem   = length(var.packages.gem) > 0 ? var.packages.gem : null
    go    = length(var.packages.go) > 0 ? var.packages.go : null
    cargo = length(var.packages.cargo) > 0 ? var.packages.cargo : null
  } : null
}

resource "anthropic_beta_environment" "this" {
  name        = var.name
  description = var.description

  config = {
    cloud = {
      networking = var.unrestricted_networking ? {
        unrestricted = {}
        limited      = null
        } : {
        unrestricted = null
        limited = {
          allowed_hosts          = length(var.allowed_hosts) > 0 ? var.allowed_hosts : null
          allow_mcp_servers      = var.allow_mcp_servers
          allow_package_managers = local.has_packages || var.allow_package_managers
        }
      }
      packages = local.package_config
    }
  }

  metadata            = length(var.metadata) > 0 ? var.metadata : null
  deletion_protection = var.deletion_protection
}
