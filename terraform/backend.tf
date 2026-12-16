# =========================================================================
# Enterprise Remote State Backend (MinIO / S3 Compliant)
# =========================================================================
terraform {
  backend "s3" {
    bucket                      = "terraform-state"
    key                         = "homelab/k3s-platform.tfstate"
    region                      = "main"
    endpoint                    = "http://192.168.1.200:9000"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    force_path_style            = true
  }
}
