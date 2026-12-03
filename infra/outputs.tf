output "aws_account_id" {
  description = "ID de la cuenta AWS"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "Región AWS del despliegue"
  value       = var.aws_region
}

output "vpc_id" {
  description = "ID de la VPC creada"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "IDs de las subredes públicas (ALB y NAT Gateway)"
  value       = module.vpc.public_subnets
}

output "private_subnet_ids" {
  description = "IDs de las subredes privadas (Nodos EKS)"
  value       = module.vpc.private_subnets
}

output "nat_gateway_ids" {
  description = "ID del único NAT Gateway"
  value       = module.vpc.natgw_ids
}

output "cluster_name" {
  description = "Nombre del clúster EKS"
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "Endpoint del plano de control de EKS"
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_oidc_issuer_url" {
  description = "URL del proveedor OIDC del clúster EKS"
  value       = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

output "alb_controller_role_arn" {
  description = "ARN del IAM Role (IRSA) para AWS Load Balancer Controller (vacío en Learner Lab)"
  value       = var.use_learner_lab ? "" : module.alb_controller_irsa_role.iam_role_arn
}

output "ecr_frontend_url" {
  description = "URL del repositorio ECR para frontend"
  value       = aws_ecr_repository.frontend.repository_url
}

output "ecr_api_url" {
  description = "URL del repositorio ECR para api"
  value       = aws_ecr_repository.api.repository_url
}

output "github_actions_role_arn" {
  description = "ARN del IAM Role para GitHub Actions OIDC (vacío en Learner Lab)"
  value       = var.use_learner_lab ? "" : aws_iam_role.github_actions_deploy[0].arn
}

output "configure_kubectl_command" {
  description = "Comando para configurar kubectl localmente"
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${aws_eks_cluster.main.name}"
}
