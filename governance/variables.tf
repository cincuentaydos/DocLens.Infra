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

variable "github_org_id" {
  description = "Numeric ID of the GitHub org/user above. Used by GitHub's immutable OIDC subject format (repo:<org>@<org_id>/<repo>@<repo_id>:...)."
  type        = string
  default     = "290475429"
}

variable "backend_repo_id" {
  description = "Numeric ID of the DocLens.Backend repository (immutable OIDC subject format, see github_org_id)."
  type        = string
  default     = "1258610338"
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
