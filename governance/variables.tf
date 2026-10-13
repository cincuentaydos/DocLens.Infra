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

# GitHub now sends the OIDC `sub` claim with immutable IDs
# (repo:{org}@{org_id}/{repo}@{repo_id}:...) — pinning them means a deleted
# and re-created org/repo with the same name can't assume these roles.
# Look them up with: curl https://api.github.com/repos/{org}/{repo} (.owner.id / .id)
variable "github_org_id" {
  description = "Immutable numeric ID of the github_org owner."
  type        = string
  default     = "290475429"
}

variable "github_repo_ids" {
  description = "Immutable numeric IDs of the repos trusted by the GitHub Actions deploy roles, keyed by repo name."
  type        = map(string)
  default = {
    "DocLens.Backend"      = "1258610338"
    "DocLens.Web.Template" = "1258611060"
  }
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
