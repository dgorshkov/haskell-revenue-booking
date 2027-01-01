# One server and its database. The same files work for AWS and for the emulator.

terraform {
  required_version = ">= 1.11"
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

provider "aws" {
  region = var.region
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "image" {
  description = "The id of the AMI made from `nix build .#ami`."
  type        = string
}

variable "password_version" {
  description = "Raise it to give the database a new password."
  type        = number
  default     = 1
}

data "aws_vpc" "default" {
  default = true
}

# Who can reach what: everyone the server, and only the server the database.

resource "aws_security_group" "server" {
  name_prefix = "revenue-booking-server-"
  vpc_id      = data.aws_vpc.default.id
  lifecycle { create_before_destroy = true }
}

resource "aws_vpc_security_group_ingress_rule" "web" {
  security_group_id = aws_security_group.server.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_egress_rule" "server" {
  security_group_id = aws_security_group.server.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_security_group" "database" {
  name_prefix = "revenue-booking-database-"
  vpc_id      = data.aws_vpc.default.id
  lifecycle { create_before_destroy = true }
}

resource "aws_vpc_security_group_ingress_rule" "database" {
  security_group_id            = aws_security_group.database.id
  referenced_security_group_id = aws_security_group.server.id
  ip_protocol                  = "tcp"
  from_port                    = aws_db_instance.database.port
  to_port                      = aws_db_instance.database.port
}

# The database. Its password is made here, handed on, and written to no state file.

ephemeral "aws_secretsmanager_random_password" "database" {
  password_length     = 40
  exclude_punctuation = true
}

resource "aws_db_instance" "database" {
  identifier_prefix      = "revenue-booking-"
  engine                 = "postgres"
  engine_version         = "16"
  instance_class         = "db.t4g.micro"
  allocated_storage      = 20
  storage_encrypted      = true
  db_name                = "revenue_booking"
  username               = "booking"
  password_wo            = ephemeral.aws_secretsmanager_random_password.database.random_password
  password_wo_version    = var.password_version
  vpc_security_group_ids = [aws_security_group.database.id]
  publicly_accessible    = false
  skip_final_snapshot    = true # A demo. Real books deserve a last copy.
}

resource "aws_ssm_parameter" "database_url" {
  name             = "/revenue-booking/database-url"
  type             = "SecureString"
  value_wo         = "postgres://${aws_db_instance.database.username}:${ephemeral.aws_secretsmanager_random_password.database.random_password}@${aws_db_instance.database.endpoint}/${aws_db_instance.database.db_name}"
  value_wo_version = var.password_version
}

# The server may read that one parameter, and nothing else.

resource "aws_iam_role" "server" {
  name_prefix = "revenue-booking-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "server" {
  role = aws_iam_role.server.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ssm:GetParameter"
      Resource = aws_ssm_parameter.database_url.arn
    }]
  })
}

resource "aws_iam_instance_profile" "server" {
  name_prefix = "revenue-booking-"
  role        = aws_iam_role.server.name
}

# A server holds no data, so a change means a new one.

resource "aws_instance" "server" {
  ami                         = var.image
  instance_type               = "t3.small"
  vpc_security_group_ids      = [aws_security_group.server.id]
  iam_instance_profile        = aws_iam_instance_profile.server.name
  associate_public_ip_address = true
  user_data_replace_on_change = true
  user_data                   = <<-EOT
    AWS_DEFAULT_REGION=${var.region}
    DATABASE_URL_PARAMETER=${aws_ssm_parameter.database_url.name}
  EOT

  metadata_options {
    http_tokens = "required"
  }

  tags = { Name = "revenue-booking" }

  depends_on = [aws_iam_role_policy.server, aws_vpc_security_group_ingress_rule.database]
}

output "server" {
  value = aws_instance.server.id
}

output "address" {
  value = "http://${aws_instance.server.public_ip}"
}
