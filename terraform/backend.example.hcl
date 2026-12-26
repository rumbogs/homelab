# Copy to backend.local.hcl (gitignored). Every stack uses the same file:
# terraform init -backend-config=../backend.local.hcl
bucket = "homelab-tfstate-<random>"
region = "eu-north-1"
