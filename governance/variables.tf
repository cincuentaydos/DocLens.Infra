variable "aws_region" {
  description = "Primary AWS region."
  type        = string
  default     = "eu-west-1"
}

variable "github_org" {
  description = "GitHub org/user the DocLens repos live under — used to scope GitHub Actions OIDC role trust policies to specific repos."
  type        = string
  default     = "cincuentaydos"
}

variable "developer_usernames" {
  description = "IAM usernames for the doclens-developers group (identity + group membership only — see main.tf's header comment on why credentials aren't managed here)."
  type        = list(string)
  default = [
    "gianclaudio.carella",
    "alexis.mengual.vazquez",
    "rodrigo.fernandez",
  ]
}
