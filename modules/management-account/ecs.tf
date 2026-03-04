# =============================================================================
# Management Account Module - ECS Cluster
# =============================================================================

# -----------------------------------------------------------------------------
# ECS Cluster
# -----------------------------------------------------------------------------

resource "aws_ecs_cluster" "main" {
  name = "${local.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  configuration {
    execute_command_configuration {
      logging = "OVERRIDE"

      log_configuration {
        cloud_watch_log_group_name = aws_cloudwatch_log_group.ecs_exec.name
      }
    }
  }

  tags = merge(var.tags, {
    Name = "${local.name_prefix}-cluster"
  })
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name = aws_ecs_cluster.main.name

  capacity_providers = ["FARGATE", "FARGATE_SPOT"]

  default_capacity_provider_strategy {
    base              = 1
    weight            = 100
    capacity_provider = "FARGATE"
  }
}

# -----------------------------------------------------------------------------
# CloudWatch Log Groups
# -----------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "ecs_exec" {
  name              = "/ecs/${local.name_prefix}/exec"
  retention_in_days = var.log_retention_days

  tags = var.tags
}

resource "aws_cloudwatch_log_group" "neo4j" {
  name              = "/ecs/${local.name_prefix}/neo4j"
  retention_in_days = var.log_retention_days

  tags = var.tags
}

resource "aws_cloudwatch_log_group" "cartography" {
  name              = "/ecs/${local.name_prefix}/cartography"
  retention_in_days = var.log_retention_days

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Secrets Manager
# -----------------------------------------------------------------------------

resource "aws_secretsmanager_secret" "neo4j_password" {
  name        = "${local.name_prefix}/neo4j-password"
  description = "Neo4j database password for Cartography"

  recovery_window_in_days = 7

  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "neo4j_password" {
  secret_id     = aws_secretsmanager_secret.neo4j_password.id
  secret_string = var.neo4j_password
}

# Neo4j auth secret in format "neo4j/password" for NEO4J_AUTH env var
resource "aws_secretsmanager_secret" "neo4j_auth" {
  name        = "${local.name_prefix}/neo4j-auth"
  description = "Neo4j authentication string for NEO4J_AUTH environment variable"

  recovery_window_in_days = 7

  tags = var.tags
}

resource "aws_secretsmanager_secret_version" "neo4j_auth" {
  secret_id     = aws_secretsmanager_secret.neo4j_auth.id
  secret_string = "neo4j/${var.neo4j_password}"
}

# -----------------------------------------------------------------------------
# EFS for Neo4j Data
# -----------------------------------------------------------------------------

resource "aws_efs_file_system" "neo4j" {
  creation_token   = "${local.name_prefix}-neo4j-data"
  encrypted        = true
  kms_key_id       = var.kms_key_arn != "" ? var.kms_key_arn : null
  performance_mode = "generalPurpose"
  throughput_mode  = "elastic"

  lifecycle_policy {
    transition_to_ia = "AFTER_30_DAYS"
  }

  tags = merge(var.tags, {
    Name = "${local.name_prefix}-neo4j-data"
  })
}

resource "aws_efs_mount_target" "neo4j" {
  count = length(local.private_subnet_ids)

  file_system_id  = aws_efs_file_system.neo4j.id
  subnet_id       = local.private_subnet_ids[count.index]
  security_groups = [aws_security_group.efs.id]
}

resource "aws_efs_access_point" "neo4j_data" {
  file_system_id = aws_efs_file_system.neo4j.id

  posix_user {
    gid = 10001
    uid = 10001
  }

  root_directory {
    path = "/neo4j/data"
    creation_info {
      owner_gid   = 10001
      owner_uid   = 10001
      permissions = "755"
    }
  }

  tags = merge(var.tags, {
    Name = "${local.name_prefix}-neo4j-data-ap"
  })
}

resource "aws_efs_access_point" "neo4j_logs" {
  file_system_id = aws_efs_file_system.neo4j.id

  posix_user {
    gid = 10001
    uid = 10001
  }

  root_directory {
    path = "/neo4j/logs"
    creation_info {
      owner_gid   = 10001
      owner_uid   = 10001
      permissions = "755"
    }
  }

  tags = merge(var.tags, {
    Name = "${local.name_prefix}-neo4j-logs-ap"
  })
}

# -----------------------------------------------------------------------------
# AWS Backup for EFS (Optional)
# -----------------------------------------------------------------------------

resource "aws_backup_vault" "neo4j" {
  count = var.enable_efs_backups ? 1 : 0

  name        = "${local.name_prefix}-neo4j-backup"
  kms_key_arn = var.kms_key_arn != "" ? var.kms_key_arn : null

  tags = var.tags
}

resource "aws_backup_plan" "neo4j" {
  count = var.enable_efs_backups ? 1 : 0

  name = "${local.name_prefix}-neo4j-backup-plan"

  rule {
    rule_name         = "daily-backup"
    target_vault_name = aws_backup_vault.neo4j[0].name
    schedule          = "cron(0 5 ? * * *)" # Daily at 5 AM UTC

    lifecycle {
      delete_after = var.backup_retention_days
    }

    copy_action {
      destination_vault_arn = aws_backup_vault.neo4j[0].arn
      lifecycle {
        delete_after = var.backup_retention_days
      }
    }
  }

  tags = var.tags
}

resource "aws_iam_role" "backup" {
  count = var.enable_efs_backups ? 1 : 0

  name = "${local.name_prefix}-backup-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "backup.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "backup" {
  count = var.enable_efs_backups ? 1 : 0

  role       = aws_iam_role.backup[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_backup_selection" "neo4j" {
  count = var.enable_efs_backups ? 1 : 0

  iam_role_arn = aws_iam_role.backup[0].arn
  name         = "${local.name_prefix}-neo4j-efs"
  plan_id      = aws_backup_plan.neo4j[0].id

  resources = [
    aws_efs_file_system.neo4j.arn
  ]
}
