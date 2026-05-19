terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.28.0"
    }
  }
}

# -----------------------------
# VPC
# -----------------------------

module "vpc" {
  source = "terraform-aws-modules/vpc/aws"

  name = "ai-devops-vpc"

  cidr = "10.0.0.0/16"

  azs = [
    "ap-south-1a",
    "ap-south-1b"
  ]

  public_subnets = [
    "10.0.1.0/24",
    "10.0.2.0/24"
  ]

  private_subnets = [
    "10.0.101.0/24",
    "10.0.102.0/24"
  ]

  enable_nat_gateway = false

  enable_dns_hostnames = true
}

# -----------------------------
# Security Group
# -----------------------------

resource "aws_security_group" "ecs_sg" {

  name   = "ecs-security-group"
  vpc_id = module.vpc.vpc_id

  ingress {
    from_port   = 8000
    to_port     = 8000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# -----------------------------
# ECS Cluster
# -----------------------------

resource "aws_ecs_cluster" "main" {
  name = "ai-devops-cluster"
}

# -----------------------------
# IAM Role
# -----------------------------

resource "aws_iam_role" "ecs_task_execution_role" {

  name = "ecsTaskExecutionRole"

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
}

resource "aws_iam_role_policy_attachment" "ecs_task_execution_role_policy" {

  role = aws_iam_role.ecs_task_execution_role.name

  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# -----------------------------
# CloudWatch Logs
# -----------------------------

resource "aws_cloudwatch_log_group" "ecs_logs" {

  name = "/ecs/ai-devops-app"

  retention_in_days = 7
}

# -----------------------------
# ECS Task Definition
# -----------------------------

resource "aws_ecs_task_definition" "app" {

  family = "ai-devops-task"

  network_mode = "awsvpc"

  requires_compatibilities = ["FARGATE"]

  cpu = "256"

  memory = "512"

  execution_role_arn = aws_iam_role.ecs_task_execution_role.arn

  container_definitions = jsonencode([
    {
      name = "ai-devops-container"

      image = "242200985357.dkr.ecr.ap-south-1.amazonaws.com/ai-devops-app:latest"

      essential = true

      portMappings = [
        {
          containerPort = 8000
          hostPort      = 8000
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = aws_cloudwatch_log_group.ecs_logs.name
          awslogs-region        = "ap-south-1"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])
}

# -----------------------------
# ECS Service
# -----------------------------

resource "aws_ecs_service" "app" {

  name = "ai-devops-service"

  cluster = aws_ecs_cluster.main.id

  task_definition = aws_ecs_task_definition.app.arn

  desired_count = 1

  launch_type = "FARGATE"

  network_configuration {

    subnets = module.vpc.public_subnets

    security_groups = [
      aws_security_group.ecs_sg.id
    ]

    assign_public_ip = true
  }

  load_balancer {

    target_group_arn = module.alb.target_groups["ecs"].arn

    container_name = "ai-devops-container"

    container_port = 8000
  }
}

##My bucket s3
resource "aws_s3_bucket" "terraform_aws" {
  bucket = "terraform-aws-bucket-s120-aiops"
  versioning {
    enabled = "true"
  }
}

module "alb" {
  source = "terraform-aws-modules/alb/aws"
  name    = "terraform-alb"
  vpc_id  = module.vpc.vpc_id
  subnets = module.vpc.public_subnets

  # Security Group
  security_group_ingress_rules = {
    all_http = {
      from_port   = 80
      to_port     = 80
      ip_protocol = "tcp"
      description = "HTTP web traffic"
      cidr_ipv4   = "0.0.0.0/0"
    }
  }
  security_group_egress_rules = {
    all = {
      ip_protocol = "-1"
      cidr_ipv4   = "10.0.0.0/16"
    }
  }

  listeners = {
    target_groups = {

      ecs = {

        backend_protocol = "HTTP"

        backend_port = 8000

        target_type = "ip"

        create_attachment = false

        health_check = {

          path = "/"

          protocol = "HTTP"

          matcher = "200"
        }
      }
    }
    http = {
      port     = 80
      protocol = "HTTP"
      forward = {
        target_group_key = "ecs"
      }
    }
  }

  tags = {
    Environment = "Development"
    Project     = "terraform-aiops"
  }
}