# =============================================================================
# Management Account Module - Application Load Balancer
# =============================================================================

# -----------------------------------------------------------------------------
# ALB for Neo4j UI (Optional - only if enable_public_access = true)
# -----------------------------------------------------------------------------

resource "aws_lb" "neo4j" {
  count = var.enable_public_access ? 1 : 0

  name               = "${local.name_prefix}-neo4j-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb[0].id]
  subnets            = local.public_subnet_ids

  enable_deletion_protection = true

  access_logs {
    bucket  = aws_s3_bucket.alb_logs[0].id
    prefix  = "neo4j-alb"
    enabled = true
  }

  tags = merge(var.tags, {
    Name = "${local.name_prefix}-neo4j-alb"
  })
}

resource "aws_lb_target_group" "neo4j" {
  count = var.enable_public_access ? 1 : 0

  name        = "${local.name_prefix}-neo4j-tg"
  port        = 7474
  protocol    = "HTTP"
  vpc_id      = local.vpc_id
  target_type = "ip"

  health_check {
    enabled             = true
    healthy_threshold   = 2
    interval            = 30
    matcher             = "200"
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    timeout             = 10
    unhealthy_threshold = 3
  }

  tags = var.tags
}

resource "aws_lb_listener" "neo4j_https" {
  count = var.enable_public_access ? 1 : 0

  load_balancer_arn = aws_lb.neo4j[0].arn
  port              = "443"
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.neo4j[0].arn
  }

  tags = var.tags
}

# -----------------------------------------------------------------------------
# S3 Bucket for ALB Access Logs
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "alb_logs" {
  count = var.enable_public_access ? 1 : 0

  bucket = "${local.name_prefix}-alb-logs-${local.account_id}"

  tags = var.tags
}

resource "aws_s3_bucket_lifecycle_configuration" "alb_logs" {
  count = var.enable_public_access ? 1 : 0

  bucket = aws_s3_bucket.alb_logs[0].id

  rule {
    id     = "expire-logs"
    status = "Enabled"

    expiration {
      days = 90
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "alb_logs" {
  count = var.enable_public_access ? 1 : 0

  bucket = aws_s3_bucket.alb_logs[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "alb_logs" {
  count = var.enable_public_access ? 1 : 0

  bucket = aws_s3_bucket.alb_logs[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_elb_service_account" "main" {}

resource "aws_s3_bucket_policy" "alb_logs" {
  count = var.enable_public_access ? 1 : 0

  bucket = aws_s3_bucket.alb_logs[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = data.aws_elb_service_account.main.arn
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.alb_logs[0].arn}/*"
      }
    ]
  })
}

# -----------------------------------------------------------------------------
# Route53 DNS Record (Optional)
# -----------------------------------------------------------------------------

resource "aws_route53_record" "neo4j" {
  count = var.enable_public_access && var.route53_zone_id != "" && var.domain_name != "" ? 1 : 0

  zone_id = var.route53_zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_lb.neo4j[0].dns_name
    zone_id                = aws_lb.neo4j[0].zone_id
    evaluate_target_health = true
  }
}
