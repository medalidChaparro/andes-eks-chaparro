# Andes Market en Amazon EKS (S09 · AP7)

Infraestructura como Código (Terraform), aplicación de 3 capas (`frontend`, `api`, `db`), manifiestos de Kubernetes, prueba de carga para HPA y pipeline CI/CD con OIDC en Amazon EKS.

- **Estudiante:** Medalid Chaparro
- **Curso:** Kubernetes y DevOps — S09 · AP7
- **Región AWS:** `us-east-1`
- **Clúster EKS:** `andes-eks-chaparro`
- **Etiquetas obligatorias:** `Proyecto=AP7`, `Alumno=chaparro-medalid`
- **Video demostrativo (5–8 min):** *(Pendiente de enlazar al finalizar las pruebas)*

---

## Estructura del repositorio

```text
andes-eks-chaparro/
├── infra/                     # Terraform: VPC, EKS, Node Group, ECR, IRSA, OIDC, Budget
├── apps/
│   ├── frontend/              # Sitio estático en Nginx unprivileged (multi-stage, no root)
│   └── api/                   # REST API Node.js + PostgreSQL (multi-stage, no root)
├── k8s/                       # Manifiestos YAML (namespace andes-prod, StatefulSet, Deployments, HPA, ALB Ingress)
├── .github/workflows/         # Pipelines GitHub Actions con AWS OIDC (sin llaves fijas)
├── load-test/                 # Script k6 de prueba de carga (> 3 min)
├── docs/                      # Informe PDF y diagrama de arquitectura
└── README.md
```

---

## 1. Prerrequisitos

- AWS CLI v2 configurado (`aws configure`) en una cuenta AWS con créditos activos.
- Terraform >= 1.6, `kubectl`, Helm 3, `k6` y Git.
- Repositorio en GitHub con la variable `AWS_ROLE_ARN` configurada en **Settings → Secrets and variables → Actions → Variables** (obtenida de los outputs de Terraform).

---

## 2. Cómo crear toda la infraestructura desde cero

### Paso 1: Aprovisionar VPC, EKS, ECR e IAM con Terraform
```bash
cd infra
cp terraform.tfvars.example terraform.tfvars
# Editar terraform.tfvars con tu usuario de GitHub y correo de alerta

terraform init
terraform plan
terraform apply
```

### Paso 2: Configurar `kubectl`
```bash
aws eks update-kubeconfig --region us-east-1 --name andes-eks-chaparro
kubectl get nodes -o wide
```

### Paso 3: Instalar complementos con Helm (`metrics-server` y AWS Load Balancer Controller)
```bash
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo add eks https://aws.github.io/eks-charts
helm repo update

helm upgrade --install metrics-server metrics-server/metrics-server -n kube-system

VPC_ID=$(terraform -chdir=infra output -raw vpc_id)
ALB_ROLE_ARN=$(terraform -chdir=infra output -raw alb_controller_role_arn)

helm upgrade --install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=andes-eks-chaparro \
  --set region=us-east-1 \
  --set vpcId="$VPC_ID" \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set "serviceAccount.annotations.eks\.amazonaws\.com/role-arn=$ALB_ROLE_ARN"
```

### Paso 4: Construir y publicar imágenes en ECR (`v1.0.0`)
Configura la variable `AWS_ROLE_ARN` en GitHub (`terraform -chdir=infra output -raw github_actions_role_arn`) y ejecuta el workflow **Build & Push Images to ECR (OIDC)** con `image_tag=v1.0.0` y `component=all`.

### Paso 5: Desplegar la aplicación de 3 capas y el Ingress ALB
```bash
kubectl apply -f k8s/00-namespace.yaml
kubectl apply -f k8s/01-storageclass.yaml

# Crear el Secret directamente en el clúster (nunca en Git)
kubectl create secret generic andes-db-secret -n andes-prod \
  --from-literal=DB_USER=andes \
  --from-literal=DB_PASSWORD='<PASSWORD_SEGURA>'

kubectl apply -f k8s/03-db-statefulset.yaml
kubectl apply -f k8s/04-api-configmap.yaml
kubectl apply -f k8s/05-api-deployment.yaml
kubectl apply -f k8s/06-api-hpa.yaml
kubectl apply -f k8s/07-frontend-deployment.yaml
kubectl apply -f k8s/08-ingress.yaml
```

### Paso 6: Ejecutar prueba de carga (HPA)
```bash
ALB_DNS=$(kubectl get ingress andes-market-ingress -n andes-prod -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
k6 run -e BASE_URL="http://${ALB_DNS}" load-test/hpa-load-test.js
```

---

## 3. Cómo destruir toda la infraestructura (control de costos)

**Importante:** Elimina primero el Ingress y el namespace para que AWS elimine el ALB y el volumen EBS antes de ejecutar `terraform destroy`.

```bash
kubectl delete -f k8s/08-ingress.yaml --ignore-not-found
kubectl delete namespace andes-prod --ignore-not-found
# Esperar ~60 segundos a que desaparezca el ALB y el volumen EBS

helm uninstall aws-load-balancer-controller -n kube-system
helm uninstall metrics-server -n kube-system

cd infra
terraform destroy -auto-approve
```

### Verificación de limpieza total (0 recursos huérfanos)
```bash
aws eks list-clusters --region us-east-1
aws elbv2 describe-load-balancers --region us-east-1
aws ec2 describe-nat-gateways --region us-east-1 --filter Name=state,Values=available
aws ec2 describe-volumes --region us-east-1 --filters Name=status,Values=available
```
