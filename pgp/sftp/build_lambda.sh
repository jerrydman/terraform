#!/usr/bin/env bash
# Vendors the Lambda's dependencies (pgpy, hvac, and hvac's own deps --
# notably `cryptography`, which has a compiled extension) into sftp/lambda/
# so `terraform apply`'s archive_file data source can zip them alongside
# pgp_workflow.py. Run this before every `terraform apply` that could pick
# up a dependency change; re-run isn't automatic, since Terraform has no
# good way to shell out safely as part of plan/apply.
#
# --platform/--only-binary force pip to fetch Lambda-compatible manylinux
# wheels instead of whatever your own machine's wheels would be -- this is
# what makes `cryptography`'s compiled extension actually load on Lambda.
set -euo pipefail
cd "$(dirname "$0")/lambda"

pip install \
  --platform manylinux2014_x86_64 \
  --implementation cp \
  --python-version 3.12 \
  --only-binary=:all: \
  --target . \
  --upgrade \
  -r requirements.txt

echo "Vendored dependencies into $(pwd). Review with 'git status' before committing --"
echo "only pgp_workflow.py and requirements.txt should usually be tracked (see .gitignore)."
