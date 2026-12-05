# Umami's front door: an internet-facing Application Load Balancer in the install's public subnets, HTTPS on 443
# with the install's certificate, plain HTTP on 80 sending people to HTTPS, and umami.<install>.nuon.run pointing
# at it. Only the ranges in allowed_cidrs may reach it.

locals {
  name  = "umami-${var.install_id}"
  cidrs = [for c in split(",", var.allowed_cidrs) : trimspace(c)]
}

data "aws_vpc" "this" {
  id = var.vpc_id
}

data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }

  tags = {
    "install.nuon.co/id"     = var.install_id
    "network.nuon.co/domain" = "public"
  }
}

resource "aws_security_group" "alb" {
  name        = "${local.name}-alb"
  description = "Umami: the load balancer"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = local.cidrs
  }

  ingress {
    description = "HTTP, answered with a redirect to HTTPS"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = local.cidrs
  }

  egress {
    description = "To the Umami tasks inside the VPC"
    from_port   = 0
    to_port     = 65535
    protocol    = "tcp"
    cidr_blocks = [data.aws_vpc.this.cidr_block]
  }
}

resource "aws_lb" "umami" {
  name                       = local.name
  load_balancer_type         = "application"
  internal                   = false
  subnets                    = data.aws_subnets.public.ids
  security_groups            = [aws_security_group.alb.id]
  drop_invalid_header_fields = true
  enable_deletion_protection = false
}

resource "aws_lb_target_group" "umami" {
  name                 = local.name
  port                 = 3000
  protocol             = "HTTP"
  target_type          = "ip"
  vpc_id               = var.vpc_id
  deregistration_delay = 30

  health_check {
    path                = "/api/heartbeat"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.umami.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.umami.arn
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.umami.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_route53_record" "umami" {
  zone_id = var.zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = aws_lb.umami.dns_name
    zone_id                = aws_lb.umami.zone_id
    evaluate_target_health = false
  }
}
