locals {
  prefix = "enterprise-aks"

  tags = {
    Environment = var.environment
    ManagedBy   = "Terraform"
    Project     = local.prefix
  }

  home_source_hash = sha256(join("", [
    filesha256("${path.root}/../../../applications/home-service/app.py"),
    filesha256("${path.root}/../../../applications/home-service/requirements.txt"),
    filesha256("${path.root}/../../../applications/home-service/Dockerfile")
  ]))

  user_source_hash = sha256(join("", [
    filesha256("${path.root}/../../../applications/user-service/app.py"),
    filesha256("${path.root}/../../../applications/user-service/requirements.txt"),
    filesha256("${path.root}/../../../applications/user-service/Dockerfile")
  ]))

  frontend_source_hash = sha256(join("", [
    filesha256("${path.root}/../../../applications/frontend/package.json"),
    filesha256("${path.root}/../../../applications/frontend/index.html"),
    filesha256("${path.root}/../../../applications/frontend/src/main.jsx"),
    filesha256("${path.root}/../../../applications/frontend/src/styles.css"),
    filesha256("${path.root}/../../../applications/frontend/Dockerfile"),
    filesha256("${path.root}/../../../applications/frontend/nginx.conf")
  ]))
}
