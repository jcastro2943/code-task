# Terraform Infrastructure & Compliance

## Prerequisites

The compliance checking script requires **jq** to be installed.

## 1. Terraform Commands

Run the following commands from the project root directory.

### Initialize Terraform

```bash
terraform -chdir=terraform init -backend=false
```

### Check Terraform Formatting

```bash
terraform -chdir=terraform fmt -check
```

### Validate Terraform Configuration

```bash
terraform -chdir=terraform validate
```

## 2. Compliance Checks

### Check Non-Compliant Configuration

```bash
./scripts/check_compliance.sh sample/non_compliant.json
```

### Check Compliant Configuration

```bash
./scripts/check_compliance.sh sample/compliant.json
```

### Run Live Compliance Check

```bash
./scripts/check_compliance.sh --live finance_prod
```

## 3. Detecting Infrastructure Drift

### 3.1 Detection Options

- Run the live checker on a schedule and alert on **UC-002** when the analysts group has a catalog-level `MODIFY` or `ALL_PRIVILEGES` grant.
- Run `terraform plan -detailed-exitcode` and review nonempty plans for unexpected grant changes without automatically applying them.
- Alert on privilege or group-membership changes and trace unexpected effective access to its source.
- Correct the grant or membership that supplied write access, then verify analysts can still read curated data but cannot write.

### 3.2 Preventive Options (More Important!)

- In Azure DevOps, use **OPA/Rego with Conftest** to reject Terraform plans that grant Finance analysts anything beyond:
  - `USE_CATALOG` on `finance_prod`.
  - `USE_SCHEMA` plus `SELECT` on curated data.
  - No grants on `raw`.
- After merge, rerun the policy check or integrate it into the pipeline and require an independent reviewer to approve the exact saved plan the deployment service principal will apply.
- Restrict production ownership, `MANAGE`, and metastore admin access to limit who can change grants outside the pipeline.
- Require approval for membership changes to the Finance engineers and owners groups so analysts do not gain write access through another group.
