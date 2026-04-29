variable "aws_region" {
  type        = string
  description = "AWS region for deployment"
}

variable "rds_instance_class" {
  type        = string
  description = "RDS PostgreSQL instance class"
  default     = "db.t3.micro"
}

variable "rds_db_name" {
  type        = string
  description = "RDS PostgreSQL database name"
  default     = "physicsdb"
}

variable "rds_master_username" {
  type        = string
  description = "RDS master username"
  sensitive   = true
}

variable "rds_master_password" {
  type        = string
  description = "RDS master password"
  sensitive   = true
}
