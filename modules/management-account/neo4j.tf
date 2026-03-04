# =============================================================================
# Management Account Module - Neo4j Service
# =============================================================================

# -----------------------------------------------------------------------------
# Neo4j Task Definition
# -----------------------------------------------------------------------------

resource "aws_ecs_task_definition" "neo4j" {
  family                   = "${local.name_prefix}-neo4j"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.neo4j_cpu
  memory                   = var.neo4j_memory_size
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.neo4j_task.arn

  container_definitions = jsonencode([
    {
      name  = "neo4j"
      image = "neo4j:${var.neo4j_version}"

      essential = true

      portMappings = [
        {
          containerPort = 7474
          hostPort      = 7474
          protocol      = "tcp"
        },
        {
          containerPort = 7687
          hostPort      = 7687
          protocol      = "tcp"
        }
      ]

      # Use secrets for authentication
      secrets = [
        {
          name      = "NEO4J_AUTH"
          valueFrom = "${aws_secretsmanager_secret.neo4j_auth.arn}"
        }
      ]

      environment = [
        {
          name  = "NEO4J_server_memory_pagecache_size"
          value = var.neo4j_pagecache_size
        },
        {
          name  = "NEO4J_server_memory_heap_initial__size"
          value = var.neo4j_heap_size
        },
        {
          name  = "NEO4J_server_memory_heap_max__size"
          value = var.neo4j_heap_size
        },
        {
          name  = "NEO4J_PLUGINS"
          value = "[\"graph-data-science\", \"apoc\"]"
        },
        {
          name  = "NEO4J_dbms_security_procedures_allowlist"
          value = "gds.*, apoc.*"
        },
        {
          name  = "NEO4J_dbms_security_procedures_unrestricted"
          value = "gds.*, apoc.*"
        },
        {
          name  = "apoc.export.file.enabled"
          value = "true"
        },
        {
          name  = "apoc.import.file.enabled"
          value = "true"
        },
        {
          name  = "apoc.import.file.use_neo4j_config"
          value = "true"
        },
        {
          name  = "NEO4J_server_bolt_listen__address"
          value = "0.0.0.0:7687"
        },
        {
          name  = "NEO4J_server_http_listen__address"
          value = "0.0.0.0:7474"
        }
      ]

      mountPoints = [
        {
          sourceVolume  = "neo4j-data"
          containerPath = "/data"
          readOnly      = false
        },
        {
          sourceVolume  = "neo4j-logs"
          containerPath = "/logs"
          readOnly      = false
        }
      ]

      healthCheck = {
        command     = ["CMD-SHELL", "wget --no-verbose --tries=1 --spider http://localhost:7474 || exit 1"]
        interval    = 30
        timeout     = 10
        retries     = 3
        startPeriod = 60
      }

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.neo4j.name
          "awslogs-region"        = local.region
          "awslogs-stream-prefix" = "neo4j"
        }
      }
    }
  ])

  volume {
    name = "neo4j-data"

    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.neo4j.id
      transit_encryption = "ENABLED"
      authorization_config {
        access_point_id = aws_efs_access_point.neo4j_data.id
        iam             = "ENABLED"
      }
    }
  }

  volume {
    name = "neo4j-logs"

    efs_volume_configuration {
      file_system_id     = aws_efs_file_system.neo4j.id
      transit_encryption = "ENABLED"
      authorization_config {
        access_point_id = aws_efs_access_point.neo4j_logs.id
        iam             = "ENABLED"
      }
    }
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Neo4j ECS Service
# -----------------------------------------------------------------------------

resource "aws_ecs_service" "neo4j" {
  name            = "${local.name_prefix}-neo4j"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.neo4j.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = local.private_subnet_ids
    security_groups  = [aws_security_group.neo4j.id]
    assign_public_ip = false
  }

  # Service discovery for Cartography to find Neo4j
  service_registries {
    registry_arn = aws_service_discovery_service.neo4j.arn
  }

  # Enable execute command for debugging
  enable_execute_command = true

  # Deployment configuration
  deployment_maximum_percent         = 100
  deployment_minimum_healthy_percent = 0

  # Load balancer (if public access enabled)
  dynamic "load_balancer" {
    for_each = var.enable_public_access ? [1] : []
    content {
      target_group_arn = aws_lb_target_group.neo4j[0].arn
      container_name   = "neo4j"
      container_port   = 7474
    }
  }

  lifecycle {
    ignore_changes = [desired_count]
  }

  depends_on = [
    aws_efs_mount_target.neo4j
  ]

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Service Discovery
# -----------------------------------------------------------------------------

resource "aws_service_discovery_private_dns_namespace" "main" {
  name        = "${local.name_prefix}.local"
  description = "Service discovery namespace for Cartography"
  vpc         = local.vpc_id

  tags = var.tags
}

resource "aws_service_discovery_service" "neo4j" {
  name = "neo4j"

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.main.id

    dns_records {
      ttl  = 10
      type = "A"
    }

    routing_policy = "MULTIVALUE"
  }

  # Health check configuration
  health_check_custom_config {}

  tags = var.tags
}

# -----------------------------------------------------------------------------
# Neo4j Task Role
# -----------------------------------------------------------------------------

resource "aws_iam_role" "neo4j_task" {
  name = "${local.name_prefix}-neo4j-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "neo4j_task" {
  name = "neo4j-task-policy"
  role = aws_iam_role.neo4j_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "elasticfilesystem:ClientMount",
          "elasticfilesystem:ClientWrite",
          "elasticfilesystem:ClientRootAccess"
        ]
        Resource = aws_efs_file_system.neo4j.arn
      },
      {
        Effect = "Allow"
        Action = [
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel",
          "ssmmessages:OpenDataChannel"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = aws_secretsmanager_secret.neo4j_auth.arn
      }
    ]
  })
}
