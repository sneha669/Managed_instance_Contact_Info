variable "region" {
    default = "us-east-1"
    description = "AWS Region"
}

variable "vpc_cidr" {
    default = "10.0.0.0/16"  
}


variable "db_name" {
  description = "Database name"
  type        = string
  default     = "contactdb"
}

variable "db_username" {
  description = "Database username"
  type        = string
  default     = "admin"
}

variable "db_password" {
  description = "Database password"
  type        = string
  default = "contactinfodb"
  sensitive   = true
}


variable "ecr_frontend_repo" {
  type = string
  default = "frontend-repo"
}

variable "ecr_backend_repo" {
  type = string
  default = "backend-repo"
}

variable "Private_subnet_cidrs" {
  description = "List of CIDR blocks for private subnets"
  type        = list(string)
  default     = ["10.0.2.0/24", "10.0.3.0/24"]
}

variable "Public_subnet_cidrs" {
  description = "List of CIDR blocks for public subnets"
  type        = list(string)
  default     = ["10.0.0.0/24", "10.0.1.0/24"]
}

