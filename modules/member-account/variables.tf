# =============================================================================
# Member Account Module - Variables
# =============================================================================

variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "organization_id" {
  type = string
}

variable "management_account_id" {
  type = string
}

variable "cartography_role_arn" {
  description = "ARN of the Cartography task role in management account"
  type        = string
}

variable "target_organizational_units" {
  description = "OU IDs to deploy the role to"
  type        = list(string)
}

variable "excluded_accounts" {
  description = "Account IDs to exclude"
  type        = list(string)
}

variable "tags" {
  type = map(string)
}
