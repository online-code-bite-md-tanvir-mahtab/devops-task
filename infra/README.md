# Terraform (run in AWS CloudShell, so no access keys are needed)

State bucket, once:

    BUCKET=devops-task-tfstate-$(aws sts get-caller-identity --query Account --output text)
    aws s3api create-bucket --bucket "$BUCKET" --region ap-south-1 \
      --create-bucket-configuration LocationConstraint=ap-south-1
    aws s3api put-bucket-versioning --bucket "$BUCKET" --versioning-configuration Status=Enabled

Apply (from `infra/`):

    terraform init -backend-config="bucket=$BUCKET" -backend-config="region=ap-south-1" \
      -backend-config="key=staging/terraform.tfstate"
    terraform plan -var-file=env/staging.tfvars -var image=ghcr.io/OWNER/devops-task:TAG \
      -var github_repository=OWNER/devops-task -out=plan.out
    terraform apply plan.out

For production use `key=production/...` with `init -reconfigure` and its tfvars file.

GitHub repository variables: `AWS_DEPLOY_ROLE_ARN`, `AWS_REGION`, `EC2_INSTANCE_ID`
(from the outputs). No secrets are needed. Without them the deploy job is skipped.

After testing: `terraform destroy` with the same variables, then delete the state bucket.
