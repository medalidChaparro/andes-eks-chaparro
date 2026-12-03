data "aws_iam_role" "lab_role" {
  count = var.use_learner_lab ? 1 : 0
  name  = var.learner_lab_role_name
}

# IAM Role propio para EKS cuando se ejecuta en cuenta AWS completa (use_learner_lab = false)
resource "aws_iam_role" "eks_cluster" {
  count = var.use_learner_lab ? 0 : 1
  name  = "${var.cluster_name}-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  count      = var.use_learner_lab ? 0 : 1
  role       = aws_iam_role.eks_cluster[0].name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_iam_role" "eks_nodes" {
  count = var.use_learner_lab ? 0 : 1
  name  = "${var.cluster_name}-node-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "eks_node_policies" {
  for_each = var.use_learner_lab ? toset([]) : toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  ])
  role       = aws_iam_role.eks_nodes[0].name
  policy_arn = each.value
}

locals {
  eks_cluster_role_arn = var.use_learner_lab ? data.aws_iam_role.lab_role[0].arn : aws_iam_role.eks_cluster[0].arn
  eks_node_role_arn    = var.use_learner_lab ? data.aws_iam_role.lab_role[0].arn : aws_iam_role.eks_nodes[0].arn
}

# Clúster Amazon EKS
resource "aws_eks_cluster" "main" {
  name     = var.cluster_name
  version  = var.cluster_version
  role_arn = local.eks_cluster_role_arn

  vpc_config {
    subnet_ids              = concat(module.vpc.private_subnets, module.vpc.public_subnets)
    endpoint_private_access = true
    endpoint_public_access  = true
  }

  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy
  ]
}

# Proveedor OIDC para IRSA (activo en cuenta propia AWS)
data "tls_certificate" "eks_oidc" {
  count = var.use_learner_lab ? 0 : 1
  url   = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "eks" {
  count           = var.use_learner_lab ? 0 : 1
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks_oidc[0].certificates[0].sha1_fingerprint]
}

# Launch Template con IMDSv2 hop_limit=2 y etiquetas obligatorias
resource "aws_launch_template" "eks_nodes" {
  name_prefix = "${var.cluster_name}-lt-"

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name     = "${var.cluster_name}-node"
      Proyecto = var.project_tag
      Alumno   = var.student_tag
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags = {
      Proyecto = var.project_tag
      Alumno   = var.student_tag
    }
  }
}

# Managed Node Group en subredes privadas (2 nodos c7i-flex.large, min 1, max 3)
resource "aws_eks_node_group" "general" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "${var.cluster_name}-ng"
  node_role_arn   = local.eks_node_role_arn
  subnet_ids      = module.vpc.private_subnets

  instance_types = var.node_instance_types
  capacity_type  = "ON_DEMAND"
  ami_type       = "AL2023_x86_64_STANDARD"

  scaling_config {
    desired_size = var.node_desired_size
    min_size     = var.node_min_size
    max_size     = var.node_max_size
  }

  update_config {
    max_unavailable = 1
  }

  launch_template {
    id      = aws_launch_template.eks_nodes.id
    version = aws_launch_template.eks_nodes.latest_version
  }

  labels = {
    role = "general"
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_node_policies
  ]
}
