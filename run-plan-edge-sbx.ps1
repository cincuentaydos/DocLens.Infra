# Run once doclens.org shows "Registered" (not "In progress") in Route 53
# Domains, and `aws route53 list-hosted-zones` shows the doclens.org. zone.
$tfArgs = @(
  "plan",
  "-var-file=envs/sbx.tfvars",
  "-target=module.edge",
  "-out=tfplan.sbx"
)
& terraform @tfArgs
