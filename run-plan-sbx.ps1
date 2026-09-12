$tfArgs = @(
  "plan",
  "-var-file=envs/sbx.tfvars",
  "-target=module.knowledge_base",
  "-out=tfplan.sbx"
)
& terraform @tfArgs
