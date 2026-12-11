The script needs jq installed

Commands for the different tasks:

terraform -chdir=terraform init -backend=false
terraform -chdir=terraform fmt -check
terraform -chdir=terraform validate

./scripts/check_compliance.sh sample/non_compliant.json
./scripts/check_compliance.sh sample/compliant.json
./scripts/check_compliance.sh --live finance_prod

How to detect drift:

1. Detection options

• Run the live checker on a schedule and alert on UC-002 when the analysts group 
has a catalog-level MODIFY or ALL_PRIVILEGES grant.
• Run terraform plan -detailed-exitcode and review nonempty plans for unexpected 
grant changes without automatically applying them.
• Alert on privilege or group-membership changes and trace unexpected effective
access to its source.
• Correct the grant or membership that supplied write access, then verify analysts 
can still read curated but cannot write.

2. Preventive options (MORE IMPORTANT!)

• In Azure DevOps, use OPA/Rego with Conftest to reject Terraform plans that 
grant Finance analysts anything beyond USE_CATALOG on finance_prod and 
USE_SCHEMA plus SELECT on curated, including any grant on raw.
• After merge, rerun the policy check or integrate with pipeline and require 
an independent reviewer to approve the exact saved plan the deployment 
service principal will apply. 
• Restrict production ownership, MANAGE, and metastore admin access to limit 
who can change grants outside the pipeline.
• Require approval for membership changes to the Finance engineers and owners 
groups so analysts do not gain write access through another group.

