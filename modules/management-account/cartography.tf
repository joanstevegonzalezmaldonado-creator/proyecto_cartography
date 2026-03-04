# =============================================================================
# Management Account Module - Cartography Task
# =============================================================================

# -----------------------------------------------------------------------------
# Cartography Task Definition
# -----------------------------------------------------------------------------

resource "aws_ecs_task_definition" "cartography" {
  family                   = "${local.name_prefix}-cartography"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.cartography_cpu
  memory                   = var.cartography_memory_size
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.cartography_task.arn

  container_definitions = jsonencode([
    {
      name  = "cartography"
      image = "ghcr.io/cartography-cncf/cartography:${var.cartography_version}"

      essential = true

      # Build command properly - Cartography expects all args after the entrypoint
      command = concat(
        [
          "--neo4j-uri", "bolt://neo4j.${aws_service_discovery_private_dns_namespace.main.name}:7687",
          "--neo4j-user", "neo4j",
          "--neo4j-password-env-var", "NEO4J_PASSWORD"
        ],
        # Only add aws-sync-all-profiles if we're using AWS module
        contains(var.selected_modules, "aws") ? ["--aws-sync-all-profiles"] : [],
        # Verbose logging
        ["-v"],
        # Specific AWS resources to sync
        var.aws_requested_syncs != "" ? ["--aws-requested-syncs", var.aws_requested_syncs] : [],
        # Selected modules
        length(var.selected_modules) > 0 ? ["--selected-modules", join(",", var.selected_modules)] : [],
        # StatsD metrics
        var.enable_statsd ? [
          "--statsd-enabled",
          "--statsd-host", var.statsd_host,
          "--statsd-port", tostring(var.statsd_port)
        ] : []
      )

      environment = [
        {
          name  = "AWS_DEFAULT_REGION"
          value = local.region
        },
        {
          name  = "AWS_REGION"
          value = local.region
        }
      ]

      secrets = [
        {
          name      = "NEO4J_PASSWORD"
          valueFrom = aws_secretsmanager_secret.neo4j_password.arn
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.cartography.name
          "awslogs-region"        = local.region
          "awslogs-stream-prefix" = "cartography"
        }
      }
    }
  ])

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Cartography Analysis Task Definition (Security Rules)
# -----------------------------------------------------------------------------

resource "aws_ecs_task_definition" "cartography_rules" {
  count = var.enable_analysis_jobs ? 1 : 0

  family                   = "${local.name_prefix}-cartography-rules"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 512
  memory                   = 1024
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.cartography_task.arn

  container_definitions = jsonencode([
    {
      name  = "cartography-rules"
      image = "ghcr.io/cartography-cncf/cartography:${var.cartography_version}"

      essential = true

      command = [
        "cartography-rules", "run", "all",
        "--uri", "bolt://neo4j.${aws_service_discovery_private_dns_namespace.main.name}:7687",
        "--neo4j-user", "neo4j",
        "--neo4j-password-env-var", "NEO4J_PASSWORD"
      ]

      secrets = [
        {
          name      = "NEO4J_PASSWORD"
          valueFrom = aws_secretsmanager_secret.neo4j_password.arn
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.cartography.name
          "awslogs-region"        = local.region
          "awslogs-stream-prefix" = "cartography-rules"
        }
      }
    }
  ])

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Blast Radius Analysis Task Definition
# -----------------------------------------------------------------------------

resource "aws_ecs_task_definition" "blast_radius_analysis" {
  count = var.enable_analysis_jobs ? 1 : 0

  family                   = "${local.name_prefix}-blast-radius"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 1024
  memory                   = 2048
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.cartography_task.arn

  container_definitions = jsonencode([
    {
      name  = "blast-radius-analysis"
      image = "neo4j:${var.neo4j_version}"

      essential = true

      # Run cypher-shell to execute blast radius queries
      entryPoint = ["/bin/bash", "-c"]
      command = [
        <<-EOT
        set -e
        echo "Waiting for Neo4j to be ready..."
        sleep 10
        
        echo "Running Blast Radius Analysis..."
        
        # Calculate blast radius for all roles
        cypher-shell -u neo4j -p "$NEO4J_PASSWORD" -a "bolt://neo4j.${aws_service_discovery_private_dns_namespace.main.name}:7687" <<'CYPHER'
        
        // Reset existing blast radius calculations
        MATCH (r:AWSRole) 
        WHERE r.blast_radius_score IS NOT NULL 
        REMOVE r.blast_radius_score, r.blast_radius_s3_count, r.blast_radius_kms_count, 
               r.blast_radius_lambda_count, r.blast_radius_dynamo_count, r.blast_radius_roles_count,
               r.high_blast_radius, r.critical_blast_radius, r.can_escalate_to_admin;
        
        // Calculate assumable roles count
        MATCH (r:AWSRole)
        OPTIONAL MATCH (r)-[:STS_ASSUMEROLE_ALLOW*1..4]->(target:AWSRole)
        WITH r, count(DISTINCT target) as roles_count
        WHERE roles_count > 0
        SET r.blast_radius_roles_count = roles_count;
        
        // Calculate S3 access via role chains
        MATCH (r:AWSRole)
        OPTIONAL MATCH (r)-[:STS_ASSUMEROLE_ALLOW*0..3]->(:AWSRole)<-[:RESOURCE]-(s3:S3Bucket)
        WITH r, count(DISTINCT s3) as s3_count
        WHERE s3_count > 0
        SET r.blast_radius_s3_count = s3_count;
        
        // Calculate KMS access via role chains  
        MATCH (r:AWSRole)
        OPTIONAL MATCH (r)-[:STS_ASSUMEROLE_ALLOW*0..3]->(:AWSRole)<-[:RESOURCE]-(kms:KMSKey)
        WITH r, count(DISTINCT kms) as kms_count
        WHERE kms_count > 0
        SET r.blast_radius_kms_count = kms_count;
        
        // Calculate Lambda access via role chains
        MATCH (r:AWSRole)
        OPTIONAL MATCH (r)-[:STS_ASSUMEROLE_ALLOW*0..3]->(:AWSRole)<-[:RESOURCE]-(lambda:AWSLambda)
        WITH r, count(DISTINCT lambda) as lambda_count
        WHERE lambda_count > 0
        SET r.blast_radius_lambda_count = lambda_count;
        
        // Calculate DynamoDB access via role chains
        MATCH (r:AWSRole)
        OPTIONAL MATCH (r)-[:STS_ASSUMEROLE_ALLOW*0..3]->(:AWSRole)<-[:RESOURCE]-(dynamo:DynamoDBTable)
        WITH r, count(DISTINCT dynamo) as dynamo_count
        WHERE dynamo_count > 0
        SET r.blast_radius_dynamo_count = dynamo_count;
        
        // Calculate overall blast radius score (weighted)
        MATCH (r:AWSRole)
        WHERE r.blast_radius_s3_count IS NOT NULL 
           OR r.blast_radius_kms_count IS NOT NULL 
           OR r.blast_radius_lambda_count IS NOT NULL 
           OR r.blast_radius_dynamo_count IS NOT NULL 
           OR r.blast_radius_roles_count IS NOT NULL
        SET r.blast_radius_score = 
            coalesce(r.blast_radius_s3_count, 0) + 
            (coalesce(r.blast_radius_kms_count, 0) * 2) + 
            coalesce(r.blast_radius_lambda_count, 0) + 
            coalesce(r.blast_radius_dynamo_count, 0) + 
            (coalesce(r.blast_radius_roles_count, 0) * 1.5);
        
        // Mark high-risk roles
        MATCH (r:AWSRole)
        WHERE r.blast_radius_score > 10
        SET r.high_blast_radius = true;
        
        // Mark critical-risk roles
        MATCH (r:AWSRole)
        WHERE r.blast_radius_score > 25
        SET r.critical_blast_radius = true;
        
        // Identify privilege escalation paths
        MATCH (r:AWSRole)-[:STS_ASSUMEROLE_ALLOW*1..4]->(admin:AWSRole)
        WHERE admin.name =~ '(?i).*admin.*' OR admin.arn CONTAINS 'AdministratorAccess'
        SET r.can_escalate_to_admin = true;
        
        // Summary output
        MATCH (r:AWSRole) WHERE r.blast_radius_score IS NOT NULL
        RETURN 'Blast Radius Analysis Complete' as status,
               count(r) as roles_analyzed,
               sum(CASE WHEN r.high_blast_radius THEN 1 ELSE 0 END) as high_risk_roles,
               sum(CASE WHEN r.critical_blast_radius THEN 1 ELSE 0 END) as critical_roles,
               sum(CASE WHEN r.can_escalate_to_admin THEN 1 ELSE 0 END) as escalation_capable;
        
        CYPHER
        
        echo "Blast Radius Analysis completed successfully!"
        EOT
      ]

      environment = [
        {
          name  = "NEO4J_URI"
          value = "bolt://neo4j.${aws_service_discovery_private_dns_namespace.main.name}:7687"
        }
      ]

      secrets = [
        {
          name      = "NEO4J_PASSWORD"
          valueFrom = aws_secretsmanager_secret.neo4j_password.arn
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.cartography.name
          "awslogs-region"        = local.region
          "awslogs-stream-prefix" = "blast-radius"
        }
      }
    }
  ])

  tags = var.tags
}

# -----------------------------------------------------------------------------
# AWS Config Profile for Cross-Account Access
# -----------------------------------------------------------------------------

# This creates an AWS CLI config file with profiles for all accounts
# that Cartography will assume roles into

resource "aws_ssm_parameter" "aws_config" {
  name        = "/${local.name_prefix}/aws-config"
  description = "AWS CLI config for Cartography cross-account access"
  type        = "String"
  value       = <<-EOT
[default]
region = ${local.region}

# The task role will assume CartographyReadOnlyRole in each member account
# This is handled by --aws-sync-all-profiles flag
EOT

  tags = var.tags
}
