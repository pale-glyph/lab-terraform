variable "config_file" {
  description = "YAML configuration file relative to this root; defaults to config.yaml."
  type        = string
  default     = "config.yaml"

  validation {
    condition     = !startswith(var.config_file, "/") && !strcontains(var.config_file, "..")
    error_message = "The workload-identity configuration file must be a relative path inside this Terraform root."
  }
}
