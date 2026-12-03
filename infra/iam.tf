data "aws_caller_identity" "current" {}

# ==============================================================================
# Roles IRSA y OIDC (activos en cuentas propias AWS: use_learner_lab = false)
# En AWS Academy Learner Lab (use_learner_lab = true) IAM CreateRole/OIDC está
# bloqueado por SCP, por lo que el clúster y los nodos reutilizan LabRole.
# ==============================================================================

# 1. IRSA para AWS Load Balancer Controller (mínimo privilegio)
module "alb_controller_irsa_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.48"

  create_role                            = !var.use_learner_lab
  role_name                              = "${var.cluster_name}-alb-controller"
  attach_load_balancer_controller_policy = true

  oidc_providers = var.use_learner_lab ? {} : {
    eks = {
      provider_arn               = aws_iam_openid_connect_provider.eks[0].arn
      namespace_service_accounts = ["kube-system:aws-load-balancer-controller"]
    }
  }
}

# 2. IRSA para Amazon EBS CSI Driver (volúmenes gp3 de PostgreSQL)
module "ebs_csi_irsa_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.48"

  create_role           = !var.use_learner_lab
  role_name             = "${var.cluster_name}-ebs-csi"
  attach_ebs_csi_policy = true

  oidc_providers = var.use_learner_lab ? {} : {
    eks = {
      provider_arn               = aws_iam_openid_connect_provider.eks[0].arn
      namespace_service_accounts = ["kube-system:ebs-csi-controller-sa"]
    }
  }
}

# 3. IRSA para Amazon CloudWatch Observability (Container Insights + Fluent Bit)
module "cloudwatch_irsa_role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.48"

  create_role = !var.use_learner_lab
  role_name   = "${var.cluster_name}-cloudwatch-obs"

  role_policy_arns = {
    cloudwatch = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
    xray       = "arn:aws:iam::aws:policy/AWSXrayWriteOnlyAccess"
  }

  oidc_providers = var.use_learner_lab ? {} : {
    eks = {
      provider_arn = aws_iam_openid_connect_provider.eks[0].arn
      namespace_service_accounts = [
        "amazon-cloudwatch:cloudwatch-agent",
        "amazon-cloudwatch:fluent-bit"
      ]
    }
  }
}

# 4. OIDC de GitHub Actions -> AWS (sin llaves fijas en cuenta propia)
data "tls_certificate" "github_actions" {
  count = var.use_learner_lab ? 0 : 1
  url   = "https://token.actions.githubusercontent.com/.well-known/openid-configuration"
}

resource "aws_iam_openid_connect_provider" "github_actions" {
  count           = var.use_learner_lab ? 0 : 1
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.github_actions[0].certificates[0].sha1_fingerprint]
}

resource "aws_iam_role" "github_actions_deploy" {
  count = var.use_learner_lab ? 0 : 1
  name  = "${var.cluster_name}-github-actions-deploy"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.github_actions[0].arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          }
          StringLike = {
            "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:*"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "github_actions_ecr_eks" {
  count = var.use_learner_lab ? 0 : 1
  name  = "${var.cluster_name}-github-actions-policy"
  role  = aws_iam_role.github_actions_deploy[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRAuth"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "ECRPushPull"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:CompleteLayerUpload",
          "ecr:InitiateLayerUpload",
          "ecr:PutImage",
          "ecr:UploadLayerPart",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer"
        ]
        Resource = [
          aws_ecr_repository.frontend.arn,
          aws_ecr_repository.api.arn
        ]
      },
      {
        Sid      = "EKSDescribe"
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster"]
        Resource = [aws_eks_cluster.main.arn]
      }
    ]
  })
}

resource "aws_eks_access_entry" "github_actions" {
  count         = var.use_learner_lab ? 0 : 1
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_iam_role.github_actions_deploy[0].arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "github_actions_edit" {
  count         = var.use_learner_lab ? 0 : 1
  cluster_name  = aws_eks_cluster.main.name
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
  principal_arn = aws_iam_role.github_actions_deploy[0].arn

  access_scope {
    type       = "namespace"
    namespaces = ["andes-prod"]
  }

  depends_on = [aws_eks_access_entry.github_actions]
}
