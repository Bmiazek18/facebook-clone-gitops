# =========================================================================
# Enterprise Remote State Backend (Cloudflare R2 / S3 Compliant)
# Endpoint is supplied at init time via:
#   terraform init -backend-config="endpoints={s3=\"https://<ACCOUNT_ID>.r2.cloudflarestorage.com\"}"
# =========================================================================
terraform {
  backend "s3" {
    bucket                      = "homelab-terraform-state"
    key                         = "homelab/k3s-platform.tfstate"
    region                      = "auto"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    use_path_style              = true
    use_lockfile                = true
  }
}
