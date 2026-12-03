variable "aws_region" {
  description = "Región de AWS donde se despliega toda la infraestructura"
  type        = string
  default     = "us-east-1"
}

variable "use_learner_lab" {
  description = "Activar compatibilidad con AWS Academy Learner Lab (usa LabRole existente en lugar de crear roles IAM/OIDC)"
  type        = bool
  default     = true
}

variable "learner_lab_role_name" {
  description = "Nombre del rol preexistente en AWS Academy Learner Lab"
  type        = string
  default     = "LabRole"
}

variable "project_tag" {
  description = "Etiqueta obligatoria Proyecto"
  type        = string
  default     = "AP7"
}

variable "student_tag" {
  description = "Etiqueta obligatoria Alumno (<apellido-nombre>)"
  type        = string
  default     = "chaparro-medalid"
}

variable "cluster_name" {
  description = "Nombre del clúster Amazon EKS"
  type        = string
  default     = "andes-eks-chaparro"
}

variable "cluster_version" {
  description = "Versión de Kubernetes con soporte estándar vigente en EKS"
  type        = string
  default     = "1.37"
}

variable "vpc_cidr" {
  description = "Bloque CIDR de la VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "availability_zones" {
  description = "Dos zonas de disponibilidad en us-east-1"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnets" {
  description = "CIDRs para las 2 subredes públicas (ALB y NAT Gateway)"
  type        = list(string)
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnets" {
  description = "CIDRs para las 2 subredes privadas (Nodos EKS y pods)"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "node_instance_types" {
  description = "Tipos de instancia elegibles en capa gratuita para el Managed Node Group"
  type        = list(string)
  default     = ["c7i-flex.large"]
}

variable "node_desired_size" {
  description = "Número deseado de nodos"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Número mínimo de nodos"
  type        = number
  default     = 1
}

variable "node_max_size" {
  description = "Número máximo de nodos"
  type        = number
  default     = 3
}

variable "github_repo" {
  description = "Repositorio de GitHub en formato <usuario>/<repo> para confiar vía OIDC"
  type        = string
  default     = ""
}

variable "budget_email" {
  description = "Correo para recibir la alerta de AWS Budget a 10 USD (en cuentas propias AWS)"
  type        = string
  default     = ""
}
