# terraform Block
terraform {
  required_version = "~>1.12"
  required_providers {
    aws = {
        source = "hashicorp/aws"
        version = "~>6.0"
    }
  }
}

# Provider Block
provider "aws" {
    region = "us-east-1"
    profile = "default"
}


# VPC and Networking

resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr

  tags = {
    Name = "contact-vpc"
  }
}

# Public Subnets
resource "aws_subnet" "Public_1" {
  vpc_id = aws_vpc.main.id
  cidr_block = var.Public_subnet_cidrs[0]
  availability_zone  = "us-east-1a"
  map_public_ip_on_launch = true

  tags = {
    Name = "Public_subnet_1"
  } 
}

resource "aws_subnet" "Public_2" {
  cidr_block = var.Public_subnet_cidrs[1]
  vpc_id = aws_vpc.main.id
  availability_zone= "us-east-1b"
  map_public_ip_on_launch = true

  tags = {
    Name = "Public_subnet_2"
  }  
}


# Private Subnets

resource "aws_subnet" "Private_1" {
  vpc_id = aws_vpc.main.id
  cidr_block = var.Private_subnet_cidrs[0]
  availability_zone= "us-east-1a"

  tags = {
    Name = "Private_subnet_1"
  }
}

resource "aws_subnet" "Private_2" {
  vpc_id = aws_vpc.main.id
  cidr_block = var.Private_subnet_cidrs[1]
  availability_zone= "us-east-1b"

  tags = {
    Name = "Private_subnet_2"
  }
}

# Internet Gateway

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "contact-igw"
  }
}

# Elastic IP for NAT Gateway
resource "aws_eip" "nat" {
  # vpc = true
} 


# NAT Gateway for private subnet internet access
resource "aws_nat_gateway" "nat" {
  allocation_id = aws_eip.nat.id
  subnet_id = aws_subnet.Public_1.id

  tags = {
    Name = "contact-nat"
  }


  depends_on = [ aws_internet_gateway.igw ]
}


# Public Route Table
resource "aws_route_table" "Public" {
  vpc_id  = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name  = "public-rt"
  }
}


# Private Route Table
resource "aws_route_table" "Private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "private-rt"
  }
}

# route Table Associations
resource "aws_route_table_association" "Public_1" {
  subnet_id = aws_subnet.Public_1.id
  route_table_id = aws_route_table.Public.id
}

resource "aws_route_table_association" "public_2" {
  subnet_id = aws_subnet.Public_2.id
  route_table_id = aws_route_table.Public.id
}

resource "aws_route_table_association" "Private_1" {
  subnet_id = aws_subnet.Private_1.id
  route_table_id = aws_route_table.Private.id
}

resource "aws_route_table_association" "Private_2" {
  subnet_id = aws_subnet.Private_2.id
  route_table_id = aws_route_table.Private.id
}

# Security Groups

# Creating SG for ALB

resource "aws_security_group" "alb" {
  name = "alb-sg"
  vpc_id = aws_vpc.main.id

  ingress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
     }

     egress {
      from_port = 0
      to_port = 0
      protocol = "-1"
      cidr_blocks = ["0.0.0.0/0"]
     }
}



# Creating SG for ECS

resource "aws_security_group" "ecs" {
  name = "ecs-sg"
  vpc_id = aws_vpc.main.id

  ingress {
    from_port = 3000
    to_port = 3000
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    from_port = 80
    to_port = 80
    protocol = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Creating Sg for RDS

resource "aws_security_group" "rds" {
  name = "rds-sg"
  vpc_id = aws_vpc.main.id

  ingress {
    from_port = 3306
    to_port = 3306
    protocol = "tcp"
    security_groups = [aws_security_group.ecs.id]
  }

  egress {
    from_port = 0
    to_port = 0
    protocol = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}


# RDS MySQL

resource "aws_db_subnet_group" "db" {
  name = "db-subnet-group"
  subnet_ids = [aws_subnet.Private_1.id, aws_subnet.Private_2.id]
}

resource "aws_db_instance" "mysql-db" {
  engine = "mysql"
  instance_class = "db.t3.micro"
  allocated_storage = 20
  db_name = var.db_name
  username = var.db_username
  password = var.db_password
  db_subnet_group_name = aws_db_subnet_group.db.name
  skip_final_snapshot = true
  publicly_accessible = false
  vpc_security_group_ids = [aws_security_group.rds.id]
}



# # ECS Cluster and Roles

resource "aws_ecs_cluster" "app" {
  name = "contact-cluster"
}

# Roles

resource "aws_iam_role" "ecs_task_execution" {
  name = "my-ecsTaskExecutionRole"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole",
      Principal = {Service = "ecs-tasks.amazonaws.com"},
      Effect = "Allow"
    }]
  }) 
}

# IAM Policy

resource "aws_iam_role_policy_attachment" "ecs_task_execution_policy" {
  role       = aws_iam_role.ecs_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}


# Creating ECR Repo Images
# For Frontend
resource "aws_ecr_repository" "frontend" {
  name = var.ecr_frontend_repo
}

# For Backend

resource "aws_ecr_repository" "backend" {
  name = var.ecr_backend_repo
}

# EC2 role access (for managed instances)

resource "aws_iam_role" "ec2_ecs_role" {
  name               = "ec2ECSRole"
  assume_role_policy = data.aws_iam_policy_document.ec2_ecs_doc.json

}

data "aws_iam_policy_document" "ec2_ecs_doc" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "ec2_ecs_policy_attach" {
  role       = aws_iam_role.ec2_ecs_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"

}

# Attach SSM 

resource "aws_iam_role_policy" "ec2_ssm_policy" {
  name = "EC2SSMPolicy"
  role = aws_iam_role.ec2_ecs_role.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "ssm:DescribeAssociation",

          "ssm:GetDeployablePatchSnapshotForInstance",
          "ssm:GetDocument",
          "ssm:DescribeDocument",
          "ssm:GetManifest",
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:ListAssociations",
          "ssm:ListInstanceAssociations",
          "ssm:UpdateInstanceAssociationStatus",
          "ssm:UpdateInstanceInformation",
          "ssmmessages:*",
          "ec2messages:*",
          "cloudwatch:PutMetricData",
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams",
          "logs:PutLogEvents"
        ],
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_instance_profile" "name" {
  name = "ec2ECSInstanceProfile"
  role = aws_iam_role.ec2_ecs_role.name
}


# Infrastructure Role for ECS to Manage Instances
resource "aws_iam_role" "ecs_infra_role" {
  name               = "ECSInfraRole"
  assume_role_policy = data.aws_iam_policy_document.ecs_infra_doc.json
}

data "aws_iam_policy_document" "ecs_infra_doc" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "ecs_infra_custom_policy" {
  name = "ecs-infra-custom-policy"
  role = aws_iam_role.ecs_infra_role.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "ec2:Describe*",
          "ec2:RunInstances",
          "ec2:TerminateInstances",
          "ec2:CreateTags",
          "ec2:DeleteTags",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeSubnets",
          "ec2:DescribeVpcs",
          "ec2:DescribeKeyPairs",
          "ec2:DescribeInstanceTypes",
          "ec2:DescribeImages",
          "ec2:DescribeVolumes",
          "ec2:AttachVolume",
          "ec2:CreateLaunchTemplate",
          "ec2:CreateLaunchTemplateVersion",
          "ec2:DeleteLaunchTemplate",
          "ec2:DeleteLaunchTemplateVersions",
          "ec2:DescribeLaunchTemplates",
          "ec2:DescribeLaunchTemplateVersions",
          "ec2:CreateFleet",
          "ec2:DescribeFleetInstances",
          "ec2:DescribeFleets"
        ],
        Resource = "*"
      },
      {
        Effect = "Allow",
        Action = ["iam:PassRole"],
        Resource = aws_iam_role.ec2_ecs_role.arn
      }
    ]
  })
}



# ECS capacity Provider (For EC2)

resource "aws_ecs_capacity_provider" "name" {
  name    = "myECSCapacityProvider"
  cluster = aws_ecs_cluster.app.name

  managed_instances_provider {
    infrastructure_role_arn = aws_iam_role.ecs_infra_role.arn
    propagate_tags          = "CAPACITY_PROVIDER"

    instance_launch_template {
      ec2_instance_profile_arn = aws_iam_instance_profile.name.arn
      monitoring               = "BASIC"

      network_configuration {
      # cluster = aws_ecs_cluster.app.name
      subnets = [aws_subnet.Private_1.id, aws_subnet.Private_2.id]

        security_groups = [aws_security_group.ecs.id]
      }

      storage_configuration {
        storage_size_gib = 30
      }

      instance_requirements {
        memory_mib {
          min = 1024
          max = 8192
        }

        vcpu_count {
          min = 1
          max = 4
        }

        instance_generations = ["current"]
        cpu_manufacturers    = ["intel", "amd"]
      }
    }
  }
}


# Role fo Task Defintion ( ECS Task Role)

resource "aws_iam_role" "ecs_task_role" {
  name = "myECSTaskRole"

  assume_role_policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        },
        Action = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy" "ecs_task_policy" {
  name = "ecs-task-policy"
  role = aws_iam_role.ecs_task_role.id

  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [
      {
        Effect = "Allow",
        Action = [
          "ssm:SendCommand",
          "ssm:StartSession",
          "ssm:DescribeSessions",
          "ssm:GetConnectionStatus",
          "rds:DescribeDBInstances",
          "s3:GetObject",
          "s3:PutObject"
        ],
        Resource = "*"
      }
    ]
  })
}
resource "aws_iam_role_policy_attachment" "ecs_task_ssm_managed" {
  role       = aws_iam_role.ecs_task_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}



# Launching the tenplate for ec2 ami

# resource "aws_launch_template" "ecs_instance" {
#   name      = "ecs-managed-instance"
#   image_id  = data.aws_ami.ecs.id
#   instance_type = "t3.micro"

#   iam_instance_profile {
#     name = aws_iam_instance_profile.name.name
#   }

#   network_interfaces {
#     subnet_id = aws_subnet.Private_1.id
#     security_groups = [aws_security_group.ecs.id]
#   }

#   monitoring {
#     enabled = true
#   }
# }



# Task Definitions for backend

  resource "aws_ecs_task_definition" "backend" {
  family = "contact-backend"
  requires_compatibilities = ["MANAGED_INSTANCES"]
  cpu = "256"
  memory = "512"
  network_mode = "awsvpc"
  execution_role_arn = aws_iam_role.ecs_task_execution.arn
  task_role_arn = aws_iam_role.ecs_task_role.arn


  container_definitions = jsonencode([{
    name = "backend"
    image = aws_ecr_repository.backend.repository_url,
    depends_on = [aws_ecr_repository.backend]
    portMappings = [{
      containerPort = 3000
      hostPort = 3000
    }],
    environment = [
      {name = "DB_HOST", value = aws_db_instance.mysql-db.address},
      {name = "DB_USER", value = var.db_username},
      {name = "DB_PASSWORD", value = var.db_password},
      {name = "DB_DATABASE", value = var.db_name}
    ],
    # To enable exec
      linuxParameters = {
        initProcessEnabled = true}
  }] 
  )
}




# Task Definition for Frontend

resource "aws_ecs_task_definition" "frontend" {
  family = "contact-frontend"
  requires_compatibilities = ["MANAGED_INSTANCES"]
  cpu = "256"
  memory = "512"
  network_mode = "awsvpc"
  execution_role_arn = aws_iam_role.ecs_task_execution.arn
  task_role_arn = aws_iam_role.ecs_task_role.arn


  container_definitions = jsonencode([{
    name = "frontend"
    image = aws_ecr_repository.frontend.repository_url,
    portMappings = [{
      containerPort = 80
      hostPort = 80}
    ],
    # To enable exec
      linuxParameters = {
        initProcessEnabled = true}
      }]) 
}

# # Load Balancer

resource "aws_alb" "frontend" {
  name = "contact-frontend-alb"
  internal = false
  load_balancer_type = "application"
  security_groups = [aws_security_group.alb.id]
  subnets = [aws_subnet.Public_1.id, aws_subnet.Public_2.id]  
}

# # Target group for Frontend

  resource "aws_alb_target_group" "frontend" {
    name = "contact-frontend-tg"
    port = 80
    protocol = "HTTP"
    vpc_id = aws_vpc.main.id


    health_check {
      path = "/"
      protocol = "HTTP"
      matcher = "200"
      interval = 30
      timeout = 5
      healthy_threshold = 2
      unhealthy_threshold = 2
    }

    target_type = "ip"
    
  }

  # Target Group gor Backend

  resource "aws_alb_target_group" "Backend" {
    name = "contact-backend-tg"
    port = 3000
    protocol = "HTTP"
    vpc_id = aws_vpc.main.id


    health_check {
      path = "/api/health"
      protocol = "HTTP"
      matcher = "200"
      interval = 30
      timeout = 5
      healthy_threshold = 2
      unhealthy_threshold = 2
    }
    target_type = "ip"
  }


  # Alb Listener

  resource "aws_alb_listener" "frontend" {
    load_balancer_arn = aws_alb.frontend.arn
    port = 80
    protocol = "HTTP"


    default_action {
      type = "forward"
      target_group_arn = aws_alb_target_group.frontend.arn
    }
  }


  # Alb listener rule
  resource "aws_alb_listener_rule" "alb-listener-backend" {
    listener_arn = aws_alb_listener.frontend.arn
    action {
      type = "forward"
      target_group_arn = aws_alb_target_group.Backend.arn
    }
    
    condition {
      path_pattern {
        values = ["/api/*"]
      }
    }
  }

# ECS Services

#For Backend
  resource "aws_ecs_service" "backend" {
  name = "contact-backend-svc"
  cluster = aws_ecs_cluster.app.id
  task_definition = aws_ecs_task_definition.backend.arn
  # launch_type = "EC2"
  desired_count = 1


  network_configuration {
    subnets = [aws_subnet.Private_1.id, aws_subnet.Private_2.id]
    security_groups = [aws_security_group.ecs.id]
    #assign_public_ip = false
  }
    capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.name.name
    weight            = 1
    base              = 1
  }
  load_balancer {
    target_group_arn = aws_alb_target_group.Backend.arn
    container_name = "backend"
    container_port = 3000
  }
  enable_execute_command = true
}

# For Frontend

resource "aws_ecs_service" "frontend" {
  name = "contact-frontend-svc"
  cluster = aws_ecs_cluster.app.id
  # launch_type = "EC2"
  task_definition = aws_ecs_task_definition.frontend.arn
  desired_count = 1


  network_configuration {
    subnets = [aws_subnet.Public_1.id, aws_subnet.Public_2.id]
    security_groups = [aws_security_group.ecs.id]
    #assign_public_ip = true
  }
  capacity_provider_strategy {
    capacity_provider = aws_ecs_capacity_provider.name.name
    weight            = 1
    base              = 1
  }
  load_balancer {
    target_group_arn = aws_alb_target_group.frontend.arn
    container_name = "frontend"
    container_port = 80
  }
  enable_execute_command = true
  depends_on = [ aws_alb_listener.frontend ]
}