# Umami itself: the official image (copied by Nuon into the install's ECR repository) as one Fargate task in the
# install's private subnets, behind the load balancer. The task reads DATABASE_URL and APP_SECRET from Secrets
# Manager at start; Terraform never sees their values. A second, short-lived container in the same task changes the
# admin password from Umami's well-known default to the one Nuon's setup stack generated, through Umami's own API,
# so the address is never left open with admin/umami.

data "aws_partition" "current" {}
data "aws_caller_identity" "current" {}

locals {
  name      = "umami-${var.install_id}"
  log_group = "/ecs/${local.name}"
  # Built from the name, known before apply, as every ARN the plan shows for a role.
  app_boundary_arn = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:policy/${local.name}-app-boundary"
  arn       = "arn:${data.aws_partition.current.partition}"
  account   = data.aws_caller_identity.current.account_id
  secrets   = [var.database_url_secret_arn, var.app_secret_arn, var.admin_password_arn]

  # What the task may do at start, and nothing else: pull its image, write its logs, read its three secrets. Every ARN
  # is built from names known before apply, so the plan the customer approves shows exactly what the role allows.
  task_statements = [
    {
      Sid      = "EcrLogin"
      Effect   = "Allow"
      Action   = ["ecr:GetAuthorizationToken"]
      Resource = "*"
    },
    {
      Sid      = "PullTheInstallImage"
      Effect   = "Allow"
      Action   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      Resource = "${local.arn}:ecr:${var.region}:${local.account}:repository/${var.install_id}"
    },
    {
      Sid      = "WriteItsLogs"
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${local.arn}:logs:${var.region}:${local.account}:log-group:${local.log_group}:*"
    },
    {
      Sid      = "ReadItsSecrets"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = local.secrets
    },
    {
      Sid       = "DecryptThoseSecrets"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = "*"
      Condition = { StringLike = { "kms:ViaService" = "secretsmanager.*.amazonaws.com" } }
    },
  ]

  # Run once beside Umami: wait for it, sign in with the default password, set the generated one. Prints only
  # status codes. A later start finds the default no longer works and does nothing.
  set_admin_password = <<-JS
    const base = 'http://127.0.0.1:3000';
    const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
    const post = (path, body, token) => fetch(base + path, { method: 'POST', headers: { 'content-type': 'application/json', ...(token ? { authorization: 'Bearer ' + token } : {}) }, body: JSON.stringify(body) });
    (async () => {
      if (!process.env.ADMIN_PASSWORD || process.env.ADMIN_PASSWORD.length < 8) { console.log('no generated admin password; left as it is'); process.exit(1); }
      let up = false;
      for (let i = 0; i < 180 && !up; i += 1) { try { up = (await fetch(base + '/api/heartbeat')).ok; } catch {} if (!up) await sleep(5000); }
      if (!up) { console.log('Umami did not answer in 15 minutes'); process.exit(1); }
      const login = await post('/api/auth/login', { username: 'admin', password: 'umami' });
      if (login.status === 401) { console.log('the admin password is no longer the default; nothing to do'); return; }
      if (!login.ok) { console.log('sign-in answered ' + login.status); process.exit(1); }
      const { token } = await login.json();
      const set = await post('/api/me/password', { currentPassword: 'umami', newPassword: process.env.ADMIN_PASSWORD }, token);
      console.log('set the generated admin password: ' + set.status);
      process.exit(set.ok ? 0 : 1);
    })();
  JS
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [var.vpc_id]
  }

  tags = {
    "install.nuon.co/id"     = var.install_id
    "network.nuon.co/domain" = "internal"
  }
}

resource "aws_ecs_cluster" "umami" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = "disabled"
  }
}

resource "aws_cloudwatch_log_group" "umami" {
  name              = local.log_group
  retention_in_days = 30
}

# The ceiling for every role this app makes: the install's AWS roles may create a role only with this boundary.
resource "aws_iam_policy" "app_boundary" {
  name        = "${local.name}-app-boundary"
  description = "The most any role the Umami install makes may do."
  policy      = jsonencode({ Version = "2012-10-17", Statement = local.task_statements })
}

resource "aws_iam_role" "task_execution" {
  depends_on = [aws_iam_policy.app_boundary]

  name                 = "${local.name}-task-exec"
  description          = "Starts the Umami task: pulls its image, writes its logs and reads its secrets."
  permissions_boundary = local.app_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account } }
    }]
  })
}

resource "aws_iam_role_policy" "task_execution" {
  name   = "start-umami"
  role   = aws_iam_role.task_execution.name
  policy = jsonencode({ Version = "2012-10-17", Statement = local.task_statements })
}

resource "aws_security_group" "service" {
  name        = "${local.name}-service"
  description = "Umami: the tasks, open only to the load balancer"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Umami port 3000, from the load balancer"
    from_port       = 3000
    to_port         = 3000
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  egress {
    description = "The image registry and Secrets Manager (through the NAT gateway) and the database"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_ecs_task_definition" "umami" {
  family                   = local.name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.cpu
  memory                   = var.memory
  execution_role_arn       = aws_iam_role.task_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name         = "umami"
      image        = "${var.image_repository}:${var.image_tag}"
      essential    = true
      portMappings = [{ containerPort = 3000, protocol = "tcp" }]
      environment = [
        { name = "DISABLE_TELEMETRY", value = "1" },
      ]
      secrets = [
        { name = "DATABASE_URL", valueFrom = var.database_url_secret_arn },
        { name = "APP_SECRET", valueFrom = var.app_secret_arn },
      ]
      healthCheck = {
        command     = ["CMD-SHELL", "curl -fsS http://127.0.0.1:3000/api/heartbeat > /dev/null || exit 1"]
        interval    = 15
        timeout     = 5
        retries     = 3
        startPeriod = 180
      }
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.umami.name
          awslogs-region        = var.region
          awslogs-stream-prefix = "umami"
        }
      }
    },
    {
      name      = "set-admin-password"
      image     = "${var.image_repository}:${var.image_tag}"
      essential = false
      command   = ["node", "-e", local.set_admin_password]
      secrets = [
        { name = "ADMIN_PASSWORD", valueFrom = var.admin_password_arn },
      ]
      dependsOn = [{ containerName = "umami", condition = "START" }]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = aws_cloudwatch_log_group.umami.name
          awslogs-region        = var.region
          awslogs-stream-prefix = "set-admin-password"
        }
      }
    },
  ])
}

resource "aws_ecs_service" "umami" {
  name             = "umami"
  cluster          = aws_ecs_cluster.umami.id
  task_definition  = aws_ecs_task_definition.umami.arn
  desired_count    = 1
  launch_type      = "FARGATE"
  platform_version = "LATEST"

  network_configuration {
    subnets          = data.aws_subnets.private.ids
    security_groups  = [aws_security_group.service.id, var.db_clients_security_group_id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = var.target_group_arn
    container_name   = "umami"
    container_port   = 3000
  }

  # The first start applies Umami's database migrations before it answers.
  health_check_grace_period_seconds = 300

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  enable_ecs_managed_tags = true
  propagate_tags          = "SERVICE"

  # The install reads Running only once Umami answers behind the load balancer.
  wait_for_steady_state = true

  timeouts {
    create = "30m"
    update = "30m"
  }

  depends_on = [aws_iam_role_policy.task_execution]
}
