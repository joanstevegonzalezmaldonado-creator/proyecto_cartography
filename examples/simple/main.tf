# =============================================================================
# Cartography Blast Radius - Simple Example
#
# This example deploys Cartography with minimal configuration.
# =============================================================================

module "cartography" {
  source = "../../"

  # Required
  organization_id       = "o-xxxxxxxxxx"       # Your AWS Organization ID
  management_account_id = "123456789012"       # Management account ID
  neo4j_password        = "SecurePassword123!" # Change this!

  # Deploy to all accounts in organization
  target_organizational_units = ["r-xxxx"] # Root OU ID

  # Optional overrides
  project_name = "cartography"
  environment  = "prod"
  region       = "us-east-1"

  # Schedule sync every 6 hours
  schedule_expression = "rate(6 hours)"

  tags = {
    Team  = "Security"
    Owner = "security@example.com"
  }
}

# Outputs
output "neo4j_ui_url" {
  value = module.cartography.neo4j_ui_url
}

output "trigger_sync_command" {
  value = module.cartography.quick_start_commands.trigger_sync
}

output "example_queries" {
  value = module.cartography.example_cypher_queries
}
