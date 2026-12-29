variable "environment" {
  type = string
  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "environment must be staging or production."
  }
}
variable "region" {
  type    = string
  default = "ap-south-1"
}
variable "instance_type" {
  type    = string
  default = "t3.micro"
}
variable "allowed_cidr" {
  type    = string
  default = "0.0.0.0/0"
}
variable "log_retention_days" {
  type    = number
  default = 7
}
variable "image" {
  type        = string
  description = "Image started on first boot, for example ghcr.io/owner/devops-task:0.1.1"
}
variable "github_repository" {
  type        = string
  description = "owner/name, with the same capitalisation as on GitHub"
}
variable "create_oidc_provider" {
  type        = bool
  default     = true
  description = "Only one GitHub provider can exist per AWS account."
}
